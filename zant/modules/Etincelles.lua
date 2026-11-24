-- zant, module Étincelles : garde l'étincelle sur les objets à ramasser.
-- Remplace Forever Loot Sparkles. Le réglage du jeu a été trouvé dans cet addon
-- (ForeverLootSparkles.lua:8-10) ; il n'apparaît pas dans le code d'interface de Blizzard,
-- donc on vérifie qu'il existe avant d'y toucher. Son effet demande parfois un redémarrage du jeu.
local _, ns = ...

local CVAR = "outlineModeShowLootEffectWhenDisabled"

ns.Module({
	id = "etincelles",
	titre = "Étincelles de butin",
	description = "Garde l'étincelle sur les objets de quête et le butin à ramasser. Un changement peut demander de relancer le jeu.",
	remplace = { "ForeverLootSparkles" },
	activer = function() return ns.TenirCVar("etincelles", CVAR, "1", true) end,
	desactiver = function() ns.LacherCVar("etincelles", CVAR) end,
})
