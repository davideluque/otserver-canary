#!/usr/bin/env python3
"""Reads Canary's 8.60 messages where they differ from the 8.60 server Ardora used before.

messages.py check <folder>            every example must read to the last byte and mean what it says
messages.py write <recorded> <folder> make the examples from recorded bytes (<name>.hex files)
"""
import json
import pathlib
import sys


class Reader:
    def __init__(self, data):
        self.data, self.at = data, 0

    def take(self, size):
        if self.at + size > len(self.data):
            raise ValueError(f"needs {size} bytes at {self.at}, message has {len(self.data)}")
        self.at += size
        return int.from_bytes(self.data[self.at - size:self.at], "little")

    def text(self):
        size = self.take(2)
        self.take(size)
        return self.data[self.at - size:self.at].decode("latin-1")

    def position(self):
        return {"x": self.take(2), "y": self.take(2), "z": self.take(1)}

    def outfit(self):
        kind = self.take(2)
        if kind == 0:
            return {"look_type": 0, "look_item": self.take(2)}
        names = ("head", "body", "legs", "feet", "addons")
        return {"look_type": kind, **{name: self.take(1) for name in names}}  # no mount


def creature(r):
    pos, stack, marker = r.position(), r.take(1), r.take(2)
    assert marker == 0x61, "a creature the client has not met"
    fields = {"pos": pos, "stack_pos": stack, "forget_id": r.take(4), "id": r.take(4), "name": r.text(), "health_percent": r.take(1), "facing": r.take(1), "outfit": r.outfit()}
    for name, size in (("light_level", 1), ("light_color", 1), ("speed", 2), ("skull", 1), ("party_shield", 1), ("guild_emblem", 1), ("blocks_path", 1)):
        fields[name] = r.take(size)
    return fields


def stats(r):
    order = (("health", 2), ("max_health", 2), ("capacity_x100", 4), ("experience", 4), ("level", 2), ("level_percent", 1), ("mana", 2), ("max_mana", 2),
             ("magic_level", 1), ("magic_percent", 1), ("soul", 1), ("stamina_minutes", 2))
    return {name: r.take(size) for name, size in order}


def outfit_window(r):
    now = r.outfit()
    return {"now": now, "choices": [{"look_type": r.take(2), "name": r.text(), "addons": r.take(1)} for _ in range(r.take(1))],
            "mounts": [{"id": r.take(2), "name": r.text()} for _ in range(r.take(1))]}


def choice_window(r):
    fields = {"window": r.take(4), "title": r.text(), "text": r.text()}
    fields["buttons"] = [{"text": r.text(), "id": r.take(1)} for _ in range(r.take(1))]
    fields["choices"] = [{"text": r.text(), "id": r.take(1)} for _ in range(r.take(1))]
    return {**fields, "escape_button": r.take(1), "enter_button": r.take(1), "priority": r.take(1)}


def text_window(r):
    # The item is written like everywhere else: a pile, a fluid or a splash has one more byte. This one is a letter.
    return {"window": r.take(4), "item": r.take(2), "longest": r.take(2), "text": r.text(), "writer": r.text(), "date": r.text()}


MESSAGES = {  # recorded name: file, about, opcode, reader
    "a0-own-stats": ("stats", "The player's numbers. Health and mana have 2 bytes, not 4.", 0xA0, stats),
    "6a": ("creature-appears", "A creature the client has not met comes into view. The outfit has no mount.", 0x6A, creature),
    "8e-outfit-changed": ("creature-outfit", "A creature changes its looks. No mount at the end.", 0x8E, lambda r: {"id": r.take(4), "outfit": r.outfit()}),
    "8e-looks-like-an-item": ("creature-looks-like-an-item", "A creature takes the looks of an item.", 0x8E, lambda r: {"id": r.take(4), "outfit": r.outfit()}),
    "8f-haste": ("creature-speed", "A creature's speed: the one its steps are made with.", 0x8F, lambda r: {"id": r.take(4), "speed": r.take(2)}),
    "c8-outfit-window": ("outfit-window", "The outfits the player may wear. The count has 1 byte, and a list of mounts follows.", 0xC8, outfit_window),
    "96-text-window": ("text-window", "Something to read. The item is written like in any other message; writer and date follow.", 0x96, text_window),
    "fa-choice-window": ("choice-window", "A question with buttons and a list. The answer is 0xF9: window (4 bytes), button (1), choice (1).", 0xFA, choice_window),
    "7b-buy": ("shop-money", "The money a player can pay with, in 8 bytes (the bank counts too), and what the NPC would buy.", 0x7B,
               lambda r: {"money": r.take(8), "goods": [{"item": r.take(2), "count": r.take(1)} for _ in range(r.take(1))]}),
}


def read(name, data):
    _, _, opcode, reader = next(m for m in MESSAGES.values() if m[0] == name)
    r = Reader(data)
    if r.take(1) != opcode:
        raise ValueError("wrong opcode")
    fields = reader(r)
    if r.at != len(data):
        raise ValueError(f"{len(data) - r.at} bytes left over")
    return fields


def main():
    if sys.argv[1] == "write":
        source, target = map(pathlib.Path, sys.argv[2:4])
        for recorded, (name, about, _, _) in MESSAGES.items():
            text = (source / f"{recorded}.hex").read_text().strip()
            example = {"version": "8.60", "server": "canary", "from": "server", "about": about, "bytes": text, "fields": read(name, bytes.fromhex(text))}
            (target / f"{name}.json").write_text(json.dumps(example, indent=2) + "\n")
        return
    files = sorted(pathlib.Path(sys.argv[2]).glob("*.json"))
    assert len(files) == len(MESSAGES), f"{len(files)} examples, expected {len(MESSAGES)}"
    for file in files:
        example = json.loads(file.read_text())
        assert read(file.stem, bytes.fromhex(example["bytes"])) == example["fields"], f"{file.name}: the bytes do not mean what the file says"
    print(f"messages: ok ({len(files)})")


main()
