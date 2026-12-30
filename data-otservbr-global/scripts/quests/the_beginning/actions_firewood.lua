-- Collecting Wood: break a branch from a dead tree, push it to Zirella's cart and use it with the cart.
local TREE, BRANCH, CART = 7753, 7752, 7751
local beginning = Storage.Quest.U8_2.TheBeginningQuest

local deadTree = Action()

function deadTree.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if player:getStorageValue(beginning.ZirellaNpcGreetStorage) ~= 6 then
		return false
	end

	local position = player:getPosition()
	if not Tile(position):getItemById(BRANCH) then
		Game.createItem(BRANCH, 1, position)
		position:sendMagicEffect(CONST_ME_POFF)
	end
	return true
end

deadTree:id(TREE)
deadTree:register()

local branch = Action()

function branch.onUse(player, item, fromPosition, target, toPosition, isHotkey)
	if target.itemid ~= CART or player:getStorageValue(beginning.ZirellaNpcGreetStorage) ~= 6 then
		return false
	end

	item:remove()
	toPosition:sendMagicEffect(CONST_ME_MAGIC_GREEN)
	player:setStorageValue(beginning.ZirellaNpcGreetStorage, 7)
	player:setStorageValue(beginning.ZirellaQuestLog, 7)
	return true
end

branch:id(BRANCH)
branch:register()
