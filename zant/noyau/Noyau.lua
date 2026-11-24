-- zant, noyau : réglages, événements, file « quand c'est permis », modules, commandes.
-- Chargé en premier. Tout l'état partagé passe par `ns`.
local addonName, ns = ...

ns.VERSION = "0.6.7"
ns.SCHEMA = 2

-- Les messages de zant dans le chat : une petite icône du jeu, le nom en or (l'or des titres du
-- jeu, 1 / 0,82 / 0), le texte en blanc cassé. Vert et rouge sont réservés aux réussites et aux
-- échecs, et seulement quand l'appelant le demande.
-- Icône en ligne « |T fichier:hauteur:largeur:x:y:largeurImage:hauteurImage:gauche:droite:haut:bas |t » :
-- Blizzard_SharedXMLBase/TextureUtil.lua:263-264 (les quatre derniers nombres rognent le liseré de
-- l'icône). Fichier : Interface\Icons\INV_Misc_Note_06, cité par Blizzard_EventTrace/Blizzard_EventTrace.toc:7.
local ICONE_CHAT = "|TInterface\\Icons\\INV_Misc_Note_06:14:14:0:0:64:64:4:60:4:60|t"
local PREFIXE = ICONE_CHAT .. " |cffffd100zant|r "
local TONS_CHAT = { texte = "|cfff0e6d2", succes = "|cff40e060", echec = "|cffff5040", discret = "|cff888888" }

-- Le texte n'est jamais retouché (il peut porter ses couleurs et des liens d'objets) : après un
-- « |r » venu du texte, la suite est dans le blanc ordinaire du chat, tout proche du nôtre.
local function ecrire(texte, couleur)
	print(PREFIXE .. couleur .. tostring(texte) .. "|r")
end

-- ns.Dire(texte) : un message ordinaire. Second paramètre facultatif : "succes" (ou true) pour
-- une réussite, en vert ; "echec" (ou false) pour un échec, en rouge.
function ns.Dire(texte, ton)
	if ton == true then ton = "succes" elseif ton == false then ton = "echec" end
	ecrire(texte, (ton ~= "discret" and TONS_CHAT[ton]) or TONS_CHAT.texte)
end

function ns.Debug(texte)
	if ZantDB and ZantDB.debug then ecrire(texte, TONS_CHAT.discret) end
end

---------------------------------------------------------------------------
-- Événements : plusieurs fonctions peuvent écouter le même événement
---------------------------------------------------------------------------
local cadre = CreateFrame("Frame")
local ecouteurs = {}

function ns.Ecouter(evenement, fonction)
	if not ecouteurs[evenement] then
		ecouteurs[evenement] = {}
		cadre:RegisterEvent(evenement)
	end
	table.insert(ecouteurs[evenement], fonction)
end

-- Chaque écouteur est isolé : une erreur dans l'un (remise à BugSack par CallErrorHandler, pas
-- cachée) ne prive pas les suivants de l'événement. Sans cela, une seule panne à l'entrée en
-- combat empêcherait le voile de se lever. Le xpcall de Lua 5.1 ne transmet pas d'arguments :
-- ils passent par ces trois variables, lues par `lancer` dès son appel (un événement déclenché
-- pendant un écouteur ne les brouille donc pas : elles sont reposées avant chaque appel).
local fonctionCourante, argumentsCourants, nombreCourant
local function lancer()
	return fonctionCourante(unpack(argumentsCourants, 1, nombreCourant))
end

cadre:SetScript("OnEvent", function(_, evenement, ...)
	local nombre, arguments = select("#", ...), { ... }
	for _, fonction in ipairs(ecouteurs[evenement]) do
		fonctionCourante, argumentsCourants, nombreCourant = fonction, arguments, nombre
		xpcall(lancer, CallErrorHandler)
	end
end)

---------------------------------------------------------------------------
-- File « quand c'est permis » : ce qui est interdit en combat attend sa fin
---------------------------------------------------------------------------
local enAttente = {}

function ns.QuandPermis(fonction)
	if not InCombatLockdown() then
		fonction()
		return true
	end
	enAttente[#enAttente + 1] = fonction
	return false
end

ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	local aRejouer = enAttente
	enAttente = {}
	-- Isolées une à une : une fonction qui plante ne fait pas perdre les suivantes.
	for _, fonction in ipairs(aRejouer) do xpcall(fonction, CallErrorHandler) end
end)

---------------------------------------------------------------------------
-- Réglages : on complète sans jamais écraser (un `false` enregistré reste `false`)
---------------------------------------------------------------------------
local DEFAUTS_COMPTE = { schema = ns.SCHEMA, debug = false, arret = false, modules = {}, cvars = {}, fenetre = {} }
local DEFAUTS_PERSONNAGE = { schema = ns.SCHEMA }

function ns.Completer(cible, defauts)
	for cle, valeur in pairs(defauts) do
		if cible[cle] == nil then
			if type(valeur) == "table" then
				cible[cle] = ns.Completer({}, valeur)
			else
				cible[cle] = valeur
			end
		elseif type(valeur) == "table" and type(cible[cle]) == "table" then
			ns.Completer(cible[cle], valeur)
		end
	end
	return cible
end

-- Réglages propres à un module, complétés par ses défauts. À appeler dans `activer`
-- (pas au chargement du fichier : ZantDB n'existe pas encore).
function ns.Reglages(id, defauts)
	ZantDB[id] = ns.Completer(ZantDB[id] or {}, defauts or {})
	return ZantDB[id]
end

-- Même chose, par personnage.
function ns.ReglagesPerso(id, defauts)
	ZantCharDB[id] = ns.Completer(ZantCharDB[id] or {}, defauts or {})
	return ZantCharDB[id]
end

---------------------------------------------------------------------------
-- Modules
---------------------------------------------------------------------------
ns.modules = {}      -- [id] = définition
ns.ordreModules = {} -- ids, dans l'ordre de déclaration

-- Définition : { id, titre, description, defaut (true si absent), remplace = { dossiers d'addons },
--                activer = function() return ok, raison end, desactiver = function() end }
function ns.Module(definition)
	definition.etat = "arrêté"
	ns.modules[definition.id] = definition
	ns.ordreModules[#ns.ordreModules + 1] = definition.id
end

-- Un module coupé reste abonné à ses événements : chaque écouteur commence par ce test.
function ns.Actif(id)
	return ns.modules[id] ~= nil and ns.modules[id].etat == "actif"
end

function ns.ModuleVoulu(id)
	local voulu = ZantDB.modules[id]
	if voulu == nil then return ns.modules[id].defaut ~= false end
	return voulu
end

function ns.ActiverModule(id)
	local module = ns.modules[id]
	if module.etat == "actif" then return end
	-- xpcall isole le module ; CallErrorHandler remet l'erreur à BugSack, on ne la cache pas.
	local sansErreur, ok, raison = xpcall(module.activer, CallErrorHandler)
	if not sansErreur then
		module.etat = "en erreur"
	elseif ok == false then
		module.etat = "indisponible"
		module.raison = raison
	else
		module.etat = "actif"
		module.raison = nil
	end
	ns.Debug("module " .. id .. " : " .. module.etat)
end

function ns.DesactiverModule(id)
	local module = ns.modules[id]
	-- Un module « en erreur » a pu planter au milieu de son activation, après avoir déjà changé
	-- quelque chose (un réglage du jeu tenu, par exemple) : on lui demande aussi de tout rendre.
	if module.etat ~= "actif" and module.etat ~= "en erreur" then
		module.etat = "arrêté"
		return
	end
	if not xpcall(module.desactiver, CallErrorHandler) then
		module.etat = "en erreur"
		return
	end
	module.etat = "arrêté"
end

-- Choix de Virgile : enregistré, puis appliqué tout de suite.
function ns.ReglerModule(id, actif)
	ZantDB.modules[id] = actif and true or false
	if actif and not ZantDB.arret then ns.ActiverModule(id) else ns.DesactiverModule(id) end
end

-- Arrêt d'urgence : tout couper et tout restaurer, sans perdre les choix par module.
function ns.Arret(arret)
	ZantDB.arret = arret and true or false
	for _, id in ipairs(ns.ordreModules) do
		if ZantDB.arret then
			ns.DesactiverModule(id)
		elseif ns.ModuleVoulu(id) then
			ns.ActiverModule(id)
		end
	end
end

-- Anciens addons encore chargés alors qu'un module actif les remplace.
function ns.Doublons(id)
	local trouves = {}
	for _, dossier in ipairs(ns.modules[id].remplace or {}) do
		if C_AddOns.IsAddOnLoaded(dossier) then trouves[#trouves + 1] = dossier end
	end
	return trouves
end

---------------------------------------------------------------------------
-- Diagnostic : affiché et enregistré, pour être relu hors du jeu
---------------------------------------------------------------------------
function ns.Diagnostic(silencieux)
	local lignes = {}
	local version, build, _, interface = GetBuildInfo()
	lignes[#lignes + 1] = "zant " .. ns.VERSION .. " — jeu " .. version .. "." .. build .. ", interface " .. tostring(interface)
	if ZantDB.arret then lignes[#lignes + 1] = "ARRÊT D'URGENCE actif (/zant on pour relancer)" end
	for _, id in ipairs(ns.ordreModules) do
		local module = ns.modules[id]
		local ligne = "module " .. id .. " : " .. module.etat
		if module.raison then ligne = ligne .. " (" .. module.raison .. ")" end
		local doublons = ns.Doublons(id)
		if #doublons > 0 then ligne = ligne .. " — ancien addon encore chargé : " .. table.concat(doublons, ", ") end
		lignes[#lignes + 1] = ligne
	end
	for _, ligne in ipairs(ns.DiagnosticCVars()) do lignes[#lignes + 1] = ligne end
	ZantDB.diag = { date = date("%d/%m/%Y %H:%M:%S"), lignes = lignes }
	if not silencieux then
		for _, ligne in ipairs(lignes) do ns.Dire(ligne) end
	end
	return lignes
end

---------------------------------------------------------------------------
-- Démarrage
---------------------------------------------------------------------------
ns.Ecouter("ADDON_LOADED", function(nom)
	if nom ~= addonName then return end
	ZantDB = ns.Completer(ZantDB or {}, DEFAUTS_COMPTE)
	ZantCharDB = ns.Completer(ZantCharDB or {}, DEFAUTS_PERSONNAGE)
	-- Schéma 2 : les valeurs d'origine mémorisées par la 0.1.0 étaient celles des anciens
	-- addons (2.6 pour le zoom). On les oublie ; elles sont reprises proprement à la connexion.
	if ZantDB.schema < 2 then
		ZantDB.cvars = {}
		ZantDB.schema = 2
	end
end)

ns.Ecouter("PLAYER_LOGIN", function()
	ZantDB.chargements = (ZantDB.chargements or 0) + 1
	if not ZantDB.arret then
		for _, id in ipairs(ns.ordreModules) do
			if ns.ModuleVoulu(id) then ns.ActiverModule(id) end
		end
	end
	-- Après les modules : rend à Virgile toute CVar que plus personne ne tient
	-- (module coupé, ou plantage du jeu pendant qu'elle était modifiée).
	ns.RendreCVarsOrphelines()
	ns.Diagnostic(true)
end)

---------------------------------------------------------------------------
-- Commandes
---------------------------------------------------------------------------
local AIDE = {
	"/zant : ouvre ou ferme la fenêtre",
	"/zant diag : état des modules et des réglages du jeu modifiés",
	"/zant test : vérifie que tout ce dont zant dépend existe encore",
	"/zant off : arrêt d'urgence, tout est coupé et restauré (/zant on pour relancer)",
	"/zant debug : messages détaillés",
}

-- Sous-commandes déclarées par les modules : /zant <mot> <suite>.
-- La fonction reçoit la suite du message, casse intacte. `aide` : une ligne, facultative.
ns.commandes = {}
ns.ordreCommandes = {}
function ns.Commande(mot, fonction, aide)
	if not ns.commandes[mot] then ns.ordreCommandes[#ns.ordreCommandes + 1] = mot end
	ns.commandes[mot] = { fonction = fonction, aide = aide }
end

-- Nom affiché dans les raccourcis clavier du jeu.
BINDING_NAME_ZANT_BASCULER = "Ouvrir ou fermer zant"
BINDING_NAME_ZANT_CINEMA = "Mode cinéma : montrer ou cacher"
BINDING_NAME_ZANT_CINEMA_MINIMAP = "Mode cinéma : montrer ou cacher la minimap"
BINDING_NAME_ZANT_EMOTES = "Fenêtre d'émotes : ouvrir ou fermer"
_G["BINDING_NAME_CLICK ZantBoutonPeche:LeftButton"] = "Pêche : équiper la canne, lancer, relever"
_G["BINDING_NAME_CLICK ZantBoutonPeche:RightButton"] = "Pêche : reprendre mon arme"

SLASH_ZANT1 = "/zant"
SlashCmdList.ZANT = function(message)
	-- Le mot de commande en minuscules ; la suite est gardée telle quelle (liens d'objets).
	local mot, suite = strtrim(message or ""):match("^(%S*)%s*(.-)$")
	local commande = mot:lower()
	if ns.commandes[commande] then
		ns.commandes[commande].fonction(suite)
	elseif commande == "" then
		ns.BasculerFenetre()
	elseif commande == "diag" then
		ns.Diagnostic()
	elseif commande == "test" then
		ns.Autotest()
	elseif commande == "off" then
		ns.Arret(true)
		ns.Dire("arrêt d'urgence : tous les modules sont coupés, les réglages du jeu sont restaurés.")
	elseif commande == "on" then
		ns.Arret(false)
		ns.Dire("modules relancés.")
	elseif commande == "debug" then
		ZantDB.debug = not ZantDB.debug
		ns.Dire("messages détaillés : " .. (ZantDB.debug and "oui" or "non"))
	else
		for _, ligne in ipairs(AIDE) do ns.Dire(ligne) end
		for _, nom in ipairs(ns.ordreCommandes) do
			if ns.commandes[nom].aide then ns.Dire(ns.commandes[nom].aide) end
		end
	end
end
