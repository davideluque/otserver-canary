-- Ardora's rates by level. Replaces data/stages.lua when the server is deployed.
-- Without a maxlevel, a stage has no upper end.
experienceStages = {
	{ minlevel = 1, maxlevel = 50, multiplier = 5 },
	{ minlevel = 51, maxlevel = 100, multiplier = 3 },
	{ minlevel = 101, multiplier = 2 },
}

skillsStages = {
	{ minlevel = 0, multiplier = 3 },
}

magicLevelStages = {
	{ minlevel = 0, multiplier = 3 },
}
