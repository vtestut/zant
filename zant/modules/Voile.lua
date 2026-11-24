-- zant, le voile : l'interface s'efface en douceur et deux bandes noires glissent en haut et
-- en bas de l'écran. Outil du module Situations ; il ne décide de rien lui-même.
--
-- Comment : UIParent:SetAlpha (pas une fonction protégée : SimpleFrameAPIDocumentation.lua:1134,
-- sans « IsProtectedFunction », contrairement à SetShown). Les bandes sont dans un cadre enfant
-- de WorldFrame, comme le fondu au noir de Blizzard (Blizzard_Commentator/FadeToBlack.xml:4) :
-- elles restent visibles quand UIParent est transparent.
--
-- Exceptions : un cadre enfant de UIParent (le chat, la minimap) peut rester visible pendant le
-- voile avec SetIgnoreParentAlpha(true) (SimpleFrameAPIDocumentation.lua:1364 ; Blizzard s'en
-- sert de la même façon dans Blizzard_SimpleCheckout.lua:55). La valeur d'origine, lue par
-- IsIgnoringParentAlpha (SimpleFrameAPIDocumentation.lua:823), est mémorisée et rendue.
-- Plusieurs demandeurs peuvent garder le même cadre visible (un message de chat, le survol de
-- la souris, une fenêtre ouverte) : il ne suit de nouveau le voile que quand le dernier le rend.
-- Un cadre interdit (IsForbidden, SimpleFrameScriptObjectAPIDocumentation.lua:242) n'est jamais touché.
--
-- Limite connue (tests en jeu 0.3.0 et 0.4.0) : sur la minimap, la flèche du joueur et parfois
-- une zone bleue restent visibles pendant le voile. Ces couches sont dessinées par le moteur du
-- jeu dans le cadre Minimap et ne suivent pas l'alpha hérité. La zone bleue est très
-- probablement la zone d'objectif de quête (MinimapFrameAPIDocumentation.lua:151-211,
-- SetQuestBlobInsideAlpha et voisines) : NON PROUVÉ hors jeu. Ces réglages n'ont pas de lecture
-- (aucun « Get »), donc pas de valeur d'origine à rendre : on n'y touche pas.
-- Le seul moyen propre de les enlever : cacher le cadre lui-même le temps du voile (V.Cacher),
-- comme le fait le jeu dans ToggleMinimap (Blizzard_Minimap/Mainline/Minimap.lua:154-167). Cela
-- a une lecture (IsShown) et se rend (Show). Hide et Show sont protégés pour un cadre protégé
-- (SimpleFrameAPIDocumentation.lua:687 et 1539) : V.Cacher refuse donc tout cadre protégé
-- (IsProtected, SimpleScriptRegionAPIDocumentation.lua:540). NON ESSAYÉ en jeu.
--
-- Garanties :
--  * l'état de repos est toujours « interface pleinement visible » (alpha 1), quoi qu'un autre
--    addon ait laissé : on ne mémorise pas un alpha d'origine qui pourrait valoir 0 ;
--  * V.Lever(true) remet l'alpha à 1 tout de suite et sans condition ;
--  * à l'entrée en combat, le voile se lève seul, même si le module Situations se trompe ;
--  * dès que l'alpha est revenu à 1, toutes les exceptions sont rendues et tout cadre caché
--    est réaffiché (et dès le début du fondu de retour pour les cadres cachés) ;
--  * le fondu passe par un minuteur court qui s'arrête dès que la cible est atteinte.
local _, ns = ...

local V = {}
ns.Voile = V

local PAS = 0.03                          -- secondes entre deux pas du fondu
local DUREE_POSE, DUREE_LEVEE = 1.5, 0.6  -- secondes pour un fondu complet
local TICS_MAX = 200                      -- borne dure : le fondu finit toujours
local PART_BANDE_MAX = 0.25               -- jamais plus d'un quart de l'écran par bande

local partBande = 0.05 -- part de la hauteur de l'écran, pour chaque bande (réglable)
local progres = 0      -- 0 : interface visible ; 1 : interface effacée, bandes en place
local cible = 0
local generation = 0   -- change à chaque ordre : un vieux minuteur ne touche plus à rien
local bandes
local exceptions = {}  -- [cadre] = { origine = sa valeur de « ignorer l'alpha du parent », qui = { [demandeur] = true } }
local DEFAUT = "defaut" -- le demandeur quand l'appelant n'en nomme pas
local caches = {}      -- [cadre] = true : affiché avant le voile, caché par nous, à réafficher

local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

local function creerBandes()
	bandes = CreateFrame("Frame", nil, WorldFrame)
	bandes:SetAllPoints(WorldFrame)
	bandes:SetFrameStrata("BACKGROUND")
	bandes:Hide()
	local haut = bandes:CreateTexture(nil, "BACKGROUND")
	haut:SetColorTexture(0, 0, 0, 1)
	haut:SetPoint("TOPLEFT", bandes, "TOPLEFT", 0, 0)
	haut:SetPoint("TOPRIGHT", bandes, "TOPRIGHT", 0, 0)
	local bas = bandes:CreateTexture(nil, "BACKGROUND")
	bas:SetColorTexture(0, 0, 0, 1)
	bas:SetPoint("BOTTOMLEFT", bandes, "BOTTOMLEFT", 0, 0)
	bas:SetPoint("BOTTOMRIGHT", bandes, "BOTTOMRIGHT", 0, 0)
	bandes.haut, bandes.bas = haut, bas
end

-- Rend à chaque cadre sa valeur d'origine.
local function rendreExceptions()
	for cadre, exception in pairs(exceptions) do
		exceptions[cadre] = nil
		cadre:SetIgnoreParentAlpha(exception.origine)
	end
end

-- Réaffiche un cadre que nous avions caché. Nous ne cachons que des cadres non protégés ; si
-- celui-ci l'est devenu entre-temps et qu'on est en combat, la file du noyau le réaffichera à
-- la fin du combat plutôt que de tenter un appel interdit.
local function reafficher(cadre)
	caches[cadre] = nil
	local protege = cadre:IsProtected()
	if InCombatLockdown() and (secret(protege) or protege ~= false) then
		ns.QuandPermis(function() cadre:Show() end)
		return
	end
	cadre:Show()
end

local function rendreCaches()
	for cadre in pairs(caches) do reafficher(cadre) end
end

local function appliquer(valeur)
	progres = valeur
	-- L'alpha d'abord : quoi qu'il arrive ensuite, l'interface est déjà revenue.
	UIParent:SetAlpha(1 - valeur)
	if valeur <= 0 then
		rendreExceptions()
		rendreCaches()
	end
	if not bandes then return end
	local hauteur = WorldFrame:GetHeight() * partBande * valeur
	if valeur > 0 and hauteur > 0 then
		bandes.haut:SetHeight(hauteur)
		bandes.bas:SetHeight(hauteur)
		bandes:Show()
	else
		bandes:Hide()
	end
end

local function fondre(vers, dureeComplete)
	cible = vers
	generation = generation + 1
	local depart = progres
	if depart == vers then
		appliquer(vers)
		return
	end
	local maGeneration, debut, tics = generation, GetTime(), 0
	local duree = dureeComplete * math.abs(vers - depart)
	local function tic()
		if generation ~= maGeneration then return end
		-- Ceinture et bretelles : jamais de pose qui continue en combat.
		if vers > 0 and InCombatLockdown() then
			V.Lever(true)
			return
		end
		tics = tics + 1
		local part = (GetTime() - debut) / duree
		if part >= 1 or tics >= TICS_MAX then
			appliquer(vers) -- cible atteinte : plus aucun minuteur
			return
		end
		appliquer(depart + (vers - depart) * part)
		C_Timer.After(PAS, tic)
	end
	C_Timer.After(PAS, tic)
end

-- Efface l'interface en douceur. Refusé en combat. Renvoie true si le voile se pose.
-- Un voile qui se pose repart sans exception : à l'appelant de les redemander.
function V.Poser()
	if InCombatLockdown() then return false end
	if not bandes then creerBandes() end
	rendreExceptions()
	rendreCaches()
	fondre(1, DUREE_POSE)
	return true
end

-- Rend l'interface. `immediat` : tout de suite, sans fondu, et sans condition.
function V.Lever(immediat)
	if immediat then
		generation = generation + 1
		cible = 0
		appliquer(0)
		return
	end
	-- Ce qui était caché revient dès le début du fondu, pour réapparaître avec le reste.
	rendreCaches()
	fondre(0, DUREE_LEVEE)
end

-- Épaisseur de chaque bande, en centièmes de la hauteur de l'écran. Prend effet tout de suite.
function V.ReglerBandes(centiemes)
	centiemes = tonumber(centiemes) or 0
	partBande = math.max(0, math.min(PART_BANDE_MAX, centiemes / 100))
	if bandes and progres > 0 then appliquer(progres) end
end

-- Garde un cadre visible malgré le voile, au nom de `qui` (un mot ; facultatif). Sans effet si
-- le voile n'est pas posé (ni en train de se poser), si le cadre est interdit ou s'il ne sait
-- pas le faire. Renvoie true si le cadre est montré.
function V.Montrer(cadre, qui)
	if cible <= 0 or type(cadre) ~= "table" then return false end
	if type(cadre.SetIgnoreParentAlpha) ~= "function" or type(cadre.IsIgnoringParentAlpha) ~= "function" then return false end
	local exception = exceptions[cadre]
	if not exception then
		if type(cadre.IsForbidden) == "function" then
			local interdit = cadre:IsForbidden()
			if secret(interdit) or interdit == true then return false end
		end
		exception = { origine = cadre:IsIgnoringParentAlpha() == true, qui = {} }
		exceptions[cadre] = exception
		cadre:SetIgnoreParentAlpha(true)
	end
	exception.qui[qui or DEFAUT] = true
	return true
end

-- `qui` ne tient plus à voir ce cadre. Quand plus personne n'y tient, le cadre retrouve sa
-- valeur d'origine : il suit de nouveau le voile.
function V.Remettre(cadre, qui)
	local exception = exceptions[cadre]
	if not exception then return end
	exception.qui[qui or DEFAUT] = nil
	if next(exception.qui) ~= nil then return end
	exceptions[cadre] = nil
	cadre:SetIgnoreParentAlpha(exception.origine)
end

-- Ce cadre est-il une exception en ce moment ? Avec `qui` : pour ce demandeur-là ?
function V.EstMontre(cadre, qui)
	local exception = exceptions[cadre]
	if not exception then return false end
	return qui == nil or exception.qui[qui] == true
end

-- Ce cadre peut-il être caché puis réaffiché sans risque, même en combat ? Seulement s'il sait
-- le faire et s'il n'est pas protégé (réponse illisible : non).
function V.PeutCacher(cadre)
	if type(cadre) ~= "table" then return false end
	for _, methode in ipairs({ "IsProtected", "IsShown", "Hide", "Show" }) do
		if type(cadre[methode]) ~= "function" then return false end
	end
	local protege = cadre:IsProtected()
	return not secret(protege) and protege == false
end

-- Cache un cadre le temps du voile (pour ce que le moteur dessine dedans et qui ne suit pas
-- l'alpha). Sans effet si le voile n'est pas posé (ni en train de se poser), si le cadre est
-- protégé ou s'il n'était pas affiché. Renvoie true si le cadre est caché par nous.
function V.Cacher(cadre)
	if cible <= 0 or not V.PeutCacher(cadre) then return false end
	if caches[cadre] then return true end
	local affiche = cadre:IsShown()
	if secret(affiche) or affiche ~= true then return false end
	caches[cadre] = true
	cadre:Hide()
	return true
end

-- Réaffiche un cadre caché par V.Cacher. Sans effet sur un cadre que nous n'avons pas caché.
function V.Reafficher(cadre)
	if caches[cadre] then reafficher(cadre) end
end

function V.EstCache(cadre) return caches[cadre] == true end

-- 0 : interface visible ; 1 : effacée. Et la valeur visée.
function V.Progres() return progres end
function V.Cible() return cible end
-- Le cadre des bandes (nil tant que le voile n'a jamais été posé). Pour les essais à blanc.
function V.Bandes() return bandes end

-- Filet de sécurité propre au voile, indépendant du moteur de situations.
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	if progres > 0 or cible > 0 then V.Lever(true) end
end)
