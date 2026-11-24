-- zant, module Caméra : distance de zoom maximale, tenue contre le jeu et les autres addons.
-- Remplace Max Camera Distance pour cet usage. 2.6 = 39 m ; la sonde du 22/11/2026
-- a montré que le client accepte cette valeur.
local _, ns = ...

local CVAR = "cameraDistanceMaxZoomFactor"
local ZOOM = "2.6"

ns.Module({
	id = "camera",
	titre = "Caméra",
	description = "Garde la distance de zoom maximale à 2,6 (le jeu s'arrête à 2,0 dans ses options), et la remet si quelque chose la change. Désactivé : la distance normale du jeu.",
	remplace = { "Max_Camera_Distance" },
	activer = function() return ns.TenirCVar("camera", CVAR, ZOOM, true) end,
	desactiver = function() ns.LacherCVar("camera", CVAR) end,
})
