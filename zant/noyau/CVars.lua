-- zant, CVars tenues : un réglage du jeu modifié par zant a un ou plusieurs
-- « détenteurs ». La valeur de Virgile est mémorisée dans ZantDB.cvars au
-- premier détenteur, et rendue quand le dernier lâche. Si un autre addon ou le
-- jeu change la valeur entre-temps, zant la remet (au plus MAX_REPRISES fois).
local _, ns = ...

local MAX_REPRISES = 5
local OUBLI_REPRISES = 60 -- secondes sans reprise après lesquelles le compte repart de zéro

local detenteurs = {} -- [cvar] = liste de { qui = , valeur = }, le dernier arrivé gagne
local reprises = {}   -- [cvar] = nombre de fois où il a fallu remettre la valeur
local derniereReprise = {} -- [cvar] = numéro de la dernière reprise (pour l'oubli)
local numeroReprise = 0
local verificationPrevue = false
local prevoirVerification -- définie plus bas

-- "2.6" et "2.600000" sont la même valeur.
local function memeValeur(a, b)
	if a == b then return true end
	local na, nb = tonumber(a), tonumber(b)
	return na ~= nil and nb ~= nil and math.abs(na - nb) < 0.0001
end
ns.MemeValeur = memeValeur

local function voulue(cvar)
	local liste = detenteurs[cvar]
	return liste and liste[#liste] and liste[#liste].valeur
end

local function ecrire(cvar, valeur)
	ns.QuandPermis(function()
		if not memeValeur(C_CVar.GetCVar(cvar), valeur) then C_CVar.SetCVar(cvar, valeur) end
	end)
end

-- Renvoie false et une raison si la CVar n'existe pas sur ce client.
-- `remplaceAddon` (facultatif) : true pour un module qui remplace un addon tenant ce même
-- réglage (Caméra, Étincelles). Pour tous les autres, la valeur d'origine est toujours celle
-- qu'on lit : c'est celle de Virgile, même si elle vaut déjà la valeur voulue.
function ns.TenirCVar(qui, cvar, valeur, remplaceAddon)
	local actuelle = C_CVar.GetCVar(cvar)
	if actuelle == nil then return false, "réglage du jeu absent : " .. cvar end
	valeur = tostring(valeur)
	if not ZantDB.cvars[cvar] then
		local origine = actuelle
		-- Déjà à la valeur voulue : elle a sans doute été posée par l'addon que ce module
		-- remplace. « Désactivé » doit alors vouloir dire « comme le jeu sans addon ».
		if remplaceAddon == true and memeValeur(actuelle, valeur) then origine = C_CVar.GetCVarDefault(cvar) or actuelle end
		ZantDB.cvars[cvar] = { origine = origine }
	end
	local liste = detenteurs[cvar] or {}
	detenteurs[cvar] = liste
	for i = #liste, 1, -1 do
		if liste[i].qui == qui then table.remove(liste, i) end
	end
	liste[#liste + 1] = { qui = qui, valeur = valeur }
	ecrire(cvar, valeur)
	return true
end

function ns.LacherCVar(qui, cvar)
	local liste = detenteurs[cvar]
	if not liste then return end
	for i = #liste, 1, -1 do
		if liste[i].qui == qui then table.remove(liste, i) end
	end
	if #liste > 0 then
		ecrire(cvar, liste[#liste].valeur)
		return
	end
	detenteurs[cvar] = nil
	reprises[cvar] = nil
	derniereReprise[cvar] = nil
	local memoire = ZantDB.cvars[cvar]
	if memoire then
		-- La mémoire n'est effacée qu'une fois la valeur réellement rendue : en combat l'écriture
		-- attend, et si le jeu plante entre-temps, la connexion suivante saura encore quoi rendre.
		ns.QuandPermis(function()
			if detenteurs[cvar] or ZantDB.cvars[cvar] ~= memoire then return end -- repris entre-temps
			if not memeValeur(C_CVar.GetCVar(cvar), memoire.origine) then C_CVar.SetCVar(cvar, memoire.origine) end
			ZantDB.cvars[cvar] = nil
		end)
	end
end

-- À la connexion, après l'activation des modules : une valeur mémorisée que
-- plus personne ne tient est rendue (module coupé entre-temps, ou plantage).
function ns.RendreCVarsOrphelines()
	for cvar, memoire in pairs(ZantDB.cvars) do
		if not detenteurs[cvar] then
			if C_CVar.GetCVar(cvar) ~= nil then ecrire(cvar, memoire.origine) end
			ZantDB.cvars[cvar] = nil
			ns.Debug("réglage rendu : " .. cvar .. " = " .. tostring(memoire.origine))
		end
	end
end

-- Remet les valeurs tenues si quelque chose les a changées.
local function verifier()
	verificationPrevue = false
	for cvar in pairs(detenteurs) do
		local cible = voulue(cvar)
		if cible and not memeValeur(C_CVar.GetCVar(cvar), cible) then
			reprises[cvar] = (reprises[cvar] or 0) + 1
			if reprises[cvar] <= MAX_REPRISES then
				ns.Debug("réglage repris : " .. cvar)
				ecrire(cvar, cible)
				-- Le compte ne vaut que pour une dispute en cours : une minute sans reprise, il
				-- repart de zéro (sinon six changements étalés sur toute une séance suffiraient
				-- pour que zant renonce jusqu'au prochain rechargement), et on revérifie.
				numeroReprise = numeroReprise + 1
				local mienne = numeroReprise
				derniereReprise[cvar] = mienne
				C_Timer.After(OUBLI_REPRISES, function()
					if derniereReprise[cvar] ~= mienne then return end
					derniereReprise[cvar] = nil
					reprises[cvar] = nil
					prevoirVerification()
				end)
			end
		end
	end
end

-- CVAR_UPDATE part pendant l'écriture elle-même : on vérifie à l'image suivante,
-- une seule fois, pour ne jamais boucler.
prevoirVerification = function()
	if verificationPrevue then return end
	verificationPrevue = true
	C_Timer.After(0, verifier)
end

ns.Ecouter("CVAR_UPDATE", prevoirVerification)
ns.Ecouter("PLAYER_ENTERING_WORLD", function()
	prevoirVerification()
	-- Certains addons réécrivent leurs réglages quelques secondes après la connexion.
	C_Timer.After(5, verifier)
end)

function ns.DiagnosticCVars()
	local lignes = {}
	for cvar, liste in pairs(detenteurs) do
		local memoire = ZantDB.cvars[cvar]
		local ligne = "réglage " .. cvar .. " = " .. tostring(C_CVar.GetCVar(cvar)) ..
			" (voulu " .. tostring(voulue(cvar)) .. " par " .. liste[#liste].qui ..
			", valeur d'origine " .. tostring(memoire and memoire.origine) .. ")"
		local n = reprises[cvar] or 0
		if n > MAX_REPRISES then
			ligne = ligne .. " — DISPUTÉ : un autre addon le change sans cesse, zant a renoncé"
		elseif n > 0 then
			ligne = ligne .. " — repris " .. n .. " fois"
		end
		lignes[#lignes + 1] = ligne
	end
	table.sort(lignes)
	return lignes
end
