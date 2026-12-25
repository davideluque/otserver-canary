-- Rates by level, in the form Canary reads. The numbers are in ardora/pace.lua. Replaces data/stages.lua when deployed.
local pace = dofile(os.getenv("ARDORA_PACE") or "pace.lua")
experienceStages = pace.stages(pace.experience)
skillsStages = pace.stages(pace.skills)
magicLevelStages = pace.stages(pace.magic)
goldRate = pace.gold
