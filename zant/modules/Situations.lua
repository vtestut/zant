-- zant, module Situations, devenu le « mode cinéma » : zant efface l'interface en douceur, pose
-- deux bandes noires, ramène une fois la caméra à une vue mémorisée, puis rend tout.
-- Les règles (quelle situation gagne, quels effets poser ou retirer, quelle famille de messages
-- montre le chat, ce que fait un appui sur le raccourci) sont dans SituationsRegles.lua ; le
-- fondu, les bandes noires et les cadres gardés visibles dans Voile.lua.
--
-- Qui décide : le raccourci (retour du test 0.5.0).
--  * le raccourci (/zant cinema) allume ou éteint le mode cinéma tout de suite, partout, même à
--    l'arrêt ; allumé, il tient jusqu'à l'appui suivant ;
--  * éteint, rien ne se passe, jamais, marche automatique ou non. La marche automatique (ou
--    l'absence) ne l'allume seule que si Virgile l'a demandé dans les réglages avancés (« Se
--    lancer tout seul », sur « non » au départ et remis à « non » une fois par la migration 2) ;
--  * à la connexion et après un /reload, il est toujours éteint : rien d'« allumé » n'est
--    enregistré. Seule exception, un déclencheur automatique que Virgile a mis sur Oui et qui
--    est vrai à cet instant ; et encore, pas s'il l'avait éteint avec sa touche (noterConge) ;
--  * le combat le suspend ; il reprend après un délai réglable.
--
-- Pendant le mode cinéma :
--  * la caméra : la vue mémorisée est appliquée UNE fois, quand le mode se pose ; ensuite zant
--    n'y touche plus, et rien n'est forcé quand le mode se lève (retour du test 0.4.1). Seule
--    exception, réglable (« vueCourse », Oui au départ) : la course automatique qui démarre
--    pendant le mode la ramène une fois à cette vue (voir marcheAuto) ;
--  * la vue de repos (seconde vue mémorisée, vue 4 du jeu) : mode allumé, la caméra la rejoint
--    quand Virgile est noté absent, ne bouge plus depuis N secondes ou est en zone de repos
--    (au choix, dans la page), et rejoint la première vue quand il revient (voir suivreRepos) ;
--  * un message d'une famille cochée, ou la saisie d'un message, fait réapparaître la fenêtre
--    de chat et sa ligne de saisie SEULES, puis elles s'effacent de nouveau ;
--  * une fenêtre qu'on ouvre (carte, sacs, personnage, fenêtre d'un addon, marchand, quête,
--    butin, confirmation...) devient visible SEULE ; le reste demeure effacé ; fermée, elle
--    redevient ordinaire ;
--  * élément par élément (chat, minimap, barres, portraits, buffs, suivi des quêtes du jeu et de
--    Questie, sacs, barre d'expérience, bouton du tiroir), Virgile choisit : « toujours » (reste
--    visible tant que l'interface est effacée), « au survol » (réapparaît quand la souris passe
--    dessus) ou « jamais ». Le chat réapparaît en plus sur un message ou une saisie ;
--  * l'infobulle du jeu (réglage « infobulle », Oui au départ) se voit quand la souris passe sur
--    quelque chose de visible : un joueur ou un monstre dans le décor, un élément resté
--    affiché, une fenêtre ouverte. Sur Non, elle ne se voit pas dans le décor (voir « Les
--    infobulles ») ;
--  * /zant cinema carte (ou son raccourci) fait passer la minimap sur « toujours », puis la
--    remet comme avant.
--
-- Mode debug : une ligne seulement quand l'état change vraiment (R.LigneJournal, retour forcé,
-- mise à niveau des réglages). La veille, les fenêtres, le survol et le chat n'écrivent rien.
--
-- Sécurité, la règle qui passe avant tout : jamais d'interface invisible au mauvais moment.
--  * combat, mort : tout est rendu tout de suite et reste suspendu ;
--  * une fenêtre d'interaction ou une confirmation que zant ne sait pas montrer seule, une
--    cinématique, un clic sur un élément d'interface resté invisible : tout est rendu tout de
--    suite, et le mode est congédié (il ne revient pas tant que la situation dure) ;
--  * changement de monde, désactivation, arrêt d'urgence, /zant visible : tout est rendu.
-- « Rendu tout de suite » = alpha de l'interface à 1 sans fondu, réglages de caméra lâchés.
local _, ns = ...

local R = ns.SituationsRegles
local V = ns.Voile
local S = {}
ns.Situations = S

local ID = "situations"
local CVAR_EPAULE = "test_cameraOverShoulder"
local VALEUR_EPAULE = "1"                     -- la valeur essayée par la sonde du 22/11/2026
-- Tant qu'ils valent 1, la caméra d'épaule n'a aucun effet visible (constaté au test 0.3.0).
-- Max_Camera_Distance/Functions.lua:3036-3041 et CVarGuard.lua:211-221 le disent pour Forever ;
-- les deux réglages existent dans Blizzard_SettingsDefinitions_Frame/Accessibility.lua:56-62.
-- Ils ne sont tenus que pendant la caméra d'épaule, décochée au départ depuis la 0.4.2.
local CVARS_CENTRAGE = { "CameraKeepCharacterCentered", "CameraReduceUnexpectedMovement" }
-- « Style de suivi de la caméra » du jeu (Blizzard_SettingsDefinitions_Frame/Controls.lua:212) ;
-- 0 = « jamais » (Controls.lua:209). Tenu à 0 tant que la vue mémorisée est en place, pour que
-- le jeu ne ramène pas la caméra de lui-même pendant qu'on avance. Voir poser.vue.
local CVAR_SUIVI = "cameraSmoothStyle"
local DUREE_ESSAI = 5
local DELAI_MONDE = 2                         -- secondes entre un changement de monde et la reprise
-- La vue du jeu que zant utilise (Bindings_Camelot.xml:1445, 1460, 1475 : SetView(5), SaveView(5),
-- ResetView(5)). La dernière des cinq : la moins susceptible de servir déjà à Virgile.
local VUE = 5
-- La vue de repos : l'emplacement juste avant (Bindings_Camelot.xml:1442, 1457, 1472 : SetView(4),
-- SaveView(4), ResetView(4)). Le jeu a cinq emplacements, pas un de plus (ses raccourcis
-- s'arrêtent à 5) ; les raccourcis « vue 1, 2, 3 » sont les premiers qu'un joueur utilise, et
-- NextView / PrevView (l.1413, 1416) les parcourent tous de toute façon. La page prévient que
-- la vue 4 est remplacée, et « Oublier » lui rend sa valeur d'usine (ResetView).
local VUE_REPOS = 4

-- La veille : tant que l'interface est effacée (et seulement là), un minuteur regarde quelles
-- fenêtres se sont ouvertes ou fermées et ce que la souris survole.
local PERIODE_VEILLE = 0.2                    -- secondes entre deux regards
local MAX_ENFANTS = 3000                      -- borne : jamais plus de cadres regardés par passage
local PROFONDEUR = 20                         -- borne : remontée de parent en parent
local MARGE_FENETRE = 0.3                     -- secondes : une fenêtre montrée depuis si peu « répond » à l'événement
-- Les demandeurs auprès du voile (V.Montrer) : chacun rend ce qu'il a demandé.
local QUI_CHAT, QUI_FENETRE, QUI_SURVOL, QUI_TOUJOURS = "chat", "fenetre", "survol", "toujours"
local QUI_INFOBULLE = "infobulle"

-- Une fenêtre d'interaction s'ouvre : elle doit être visible tout de suite. zant la cherche
-- (voir « Les fenêtres ») ; s'il ne la trouve pas à l'image suivante, toute l'interface revient.
local FENETRES = {
	"PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "GOSSIP_SHOW", "MERCHANT_SHOW",
	"QUEST_DETAIL", "QUEST_GREETING", "QUEST_PROGRESS", "QUEST_COMPLETE",
	"LOOT_OPENED", "START_LOOT_ROLL", "TRADE_SHOW", "MAIL_SHOW", "TAXIMAP_OPENED",
	"RESURRECT_REQUEST", "CONFIRM_SUMMON", "READY_CHECK", "PARTY_INVITE_REQUEST", "DUEL_REQUESTED",
}
-- Exception : avec le butin automatique, LOOT_OPENED arrive sans qu'aucune fenêtre s'ouvre (à
-- la pêche, à chaque prise). Pas de fenêtre, donc rien d'invisible à cliquer : on ne rend rien.
local SANS_REPLI = { LOOT_OPENED = true }
-- Ce qui rend toujours toute l'interface (le jeu cache alors UIParent lui-même).
local TOUT_REND = { "CINEMATIC_START", "PLAY_MOVIE" }

-- Les cadres du jeu qui ont leurs propres règles (barres d'action, portraits, suivi des quêtes,
-- minimap, chat...) : ils ne sont jamais pris pour une fenêtre qu'on vient d'ouvrir, même quand
-- le jeu les affiche pendant le mode (une cible, un familier, une barre de sort). Ce n'est
-- qu'une liste de noms à ignorer : un nom absent de ce client ne coûte rien. Sources :
-- Blizzard_ActionBar/Mainline/MainActionBar.xml:29, PetActionBar.xml:33, StanceBar.xml:12,
-- PossessActionBar.xml:13, Shared/MultiActionBars.xml:45-163, Shared/ExtraActionBar.xml:93,
-- Blizzard_OverrideActionBar/OverrideActionBar.xml:10, Blizzard_UnitFrame/Mainline/PlayerFrame.xml:13,
-- TargetFrame.xml:549, 572 et 607, PetFrame.xml:11, Shared/PartyFrame.xml:3,
-- Blizzard_CompactRaidFrames (Container.xml:3, Manager.xml:112), Blizzard_BuffFrame/BuffFrame.xml:6 et 87,
-- Blizzard_ObjectiveTracker.xml:3, Blizzard_UIPanels_Game/Vanilla/QuestLogFrame.xml:951 (QuestWatchFrame),
-- Blizzard_Minimap/Mainline/Minimap.xml:3, Blizzard_MicroMenu (MicroMenuContainer.xml:4 et 11),
-- Blizzard_MainMenuBarBagButtons/Camelot/MainMenuBarBagButtons.xml:51, StatusTrackingBar.xml:35,
-- DurabilityFrame.xml:3, UnitPowerBarAlt.xml:204, FloatingChatFrame.xml:695,
-- UIErrorsFrame.xml:3, ZoneText.xml:57, LossOfControlFrame.xml:4, VehicleSeatIndicator.xml:54.
-- Volontairement absents : la barre de souffle (on doit la voir si on se noie), le texte de
-- zone, les alertes et les jets de butin, qui apparaissent donc seuls quand le jeu les affiche.
local RESERVES = {}
for _, nom in ipairs({
	"MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
	"MultiBar5", "MultiBar6", "MultiBar7", "PetActionBar", "StanceBar", "PossessActionBar", "OverrideActionBar",
	"ExtraActionBarFrame", "ExtraAbilityContainer", "ZoneAbilityFrame", "MainMenuBarVehicleLeaveButton",
	"PlayerFrame", "TargetFrame", "TargetFrameToT", "FocusFrame", "PetFrame", "PartyFrame",
	"CompactRaidFrameContainer", "CompactRaidFrameManager", "BossTargetFrameContainer",
	"BuffFrame", "DebuffFrame", "TemporaryEnchantFrame", "PlayerCastingBarFrame", "CastingBarFrame",
	"TotemFrame", "ComboFrame", "ObjectiveTrackerFrame", "QuestWatchFrame", "QuestTimerFrame",
	"MinimapCluster", "Minimap", "MicroMenuContainer", "MicroMenu", "MicroButtonAndBagsBar", "BagsBar",
	"StatusTrackingBarManager", "DurabilityFrame", "VehicleSeatIndicator", "EncounterBar",
	"GeneralDockManager", "UIErrorsFrame", "ActionStatus", "AutoFollowStatus", "LossOfControlFrame",
	-- Ajouts de la 0.5.1 : les autres cadres d'auras (Blizzard_BuffFrame/BuffFrame.xml:139,
	-- ExternalDefensivesFrame.xml:3) et le suivi des quêtes de Questie, que Questie montre et
	-- cache lui-même selon les quêtes suivies (Questie/Modules/Tracker/TrackerBaseFrame.lua:33,
	-- QuestieTracker.lua:656, 1021-1026).
	"DeadlyDebuffFrame", "ExternalDefensivesFrame", "Questie_BaseFrame",
}) do RESERVES[nom] = true end
-- Les fenêtres de chat, leurs onglets et leur ligne de saisie (« ChatFrame1EditBox ») suivent
-- les règles du chat ; les cadres de raid et de boss sont des portraits.
local MOTIFS_RESERVES = { "^ChatFrame%d", "^CompactRaidFrame", "^Boss%dTargetFrame", "^PartyMemberFrame" }

-- Ce qui peut rester visible, élément par élément (réglages.visible, R.ELEMENTS). Le chat, la
-- minimap et le bouton du tiroir sont trouvés par cadresChat, cadreMinimap et boutonTiroir ;
-- les autres par ces noms, cherchés de nouveau à CHAQUE usage (un addon peut recréer son cadre).
-- Tous sont posés directement sur UIParent, condition pour que « ignorer l'alpha du parent »
-- les rende visibles. Un élément dont aucun cadre n'existe est grisé dans la page. Sources :
--  * barres : mêmes fichiers que RESERVES ;
--  * joueur : Blizzard_UnitFrame/Mainline/PlayerFrame.xml:13 (parent UIParent) ;
--  * cible : Blizzard_UnitFrame/Mainline/TargetFrame.xml:549 ;
--  * auras : Blizzard_BuffFrame/BuffFrame.xml:6 (BuffFrame) et 87 (DebuffFrame), tous deux du
--    modèle BaseAuraFrameTemplate, parent UIParent (BuffFrame.xml:4) ;
--  * quetes : Blizzard_ObjectiveTracker.xml:3, Blizzard_UIPanels_Game/Vanilla/QuestLogFrame.xml:951,
--    et Questie : « Questie_BaseFrame », créé sur UIParent (Questie/Modules/Tracker/TrackerBaseFrame.lua:33),
--    dont l'en-tête et la liste des quêtes sont des enfants (TrackerHeaderFrame.lua:37,
--    TrackerQuestFrame.lua:22). Limite : les boutons d'objet de quête de Questie sont des
--    boutons sécurisés posés à part sur UIParent (LinePool/TrackerItemButton.lua:24) ; ils ne
--    suivent pas ce choix ;
--  * sacs : Blizzard_MicroMenu/Mainline/MicroMenuContainer.xml:4 et 11,
--    Blizzard_MainMenuBarBagButtons/Camelot/MainMenuBarBagButtons.xml:51 ;
--  * experience : Blizzard_StatusTrackingBar/Mainline/StatusTrackingBar.xml:35 (parent UIParent ;
--    il contient les barres d'expérience et de réputation, l.41 et 49).
local NOMS_ELEMENTS = {
	barres = { "MainActionBar", "MainMenuBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarLeft", "MultiBarRight",
		"MultiBar5", "MultiBar6", "MultiBar7", "StanceBar", "PetActionBar" },
	joueur = { "PlayerFrame" },
	cible = { "TargetFrame" },
	auras = { "BuffFrame", "DebuffFrame" },
	quetes = { "ObjectiveTrackerFrame", "QuestWatchFrame", "Questie_BaseFrame" },
	sacs = { "MicroMenuContainer", "MicroButtonAndBagsBar", "BagsBar" },
	experience = { "StatusTrackingBarManager" },
}

-- Sans elles, le module se déclare indisponible.
local REQUIS = {
	"hooksecurefunc", "WorldFrame", "ToggleAutoRun", "StartAutoRun", "StopAutoRun",
	"StaticPopup_Show", "GetMouseFoci",
	"IsResting", "IsMounted", "UnitIsAFK", "UnitIsDeadOrGhost", "GetShapeshiftForm",
}

local RAISONS = { combat = "pas en combat", mort = "pas tant que tu es mort" }
-- Pourquoi le mode s'est allumé sans la touche, dit simplement (message de la connexion).
local CAUSES_AUTO = {
	absent = "parce que tu es noté absent (AFK)",
	voyage = "parce que la marche automatique est lancée",
	repos = "parce que tu es dans une zone de repos",
}
local ATTENTES = {
	combat = " : l'interface s'effacera après le combat.",
	mort = " : l'interface s'effacera quand tu seras de nouveau en vie.",
}

local reglages
local etat = { effets = {} }
local contexte = { combat = false, mort = false, pause = false, marcheAuto = false, repos = false, absent = false, monture = false, immobile = false, forme = 0 }
local combatVu, mortVue = false, false
local auRepos = false        -- zant a envoyé la caméra à la vue de repos, et ne l'a pas encore ramenée
local bouge = false          -- le personnage se déplace (PLAYER_STARTED_MOVING / PLAYER_STOPPED_MOVING)
local generationImmobile = 0 -- le compte des secondes d'immobilité en cours
local connexion = false      -- la prochaine évaluation est la première depuis un écran de chargement
local dernierSuspendu        -- "combat", "mort", "pause" ou nil, à la dernière évaluation (pour prévenir la page)
local zoomAvant              -- distance de caméra avant l'effet « zoom », ou nil
local vueAppliquee = false   -- la vue mémorisée a déjà été appliquée depuis que le mode est posé
local generationEssai, generationEvaluation, generationPause, generationChat = 0, 0, 0, 0
local generationVeille = 0
local chatMontre             -- liste des cadres de chat gardés visibles, ou nil
local fenetres = {}          -- [cadre] = true : fenêtre ouverte pendant le mode, gardée visible
local infobulles = {}        -- [cadre] = true : infobulle gardée visible
local connus = {}            -- [cadre] = true : cadre posé sur UIParent, vu affiché, décision prise
local derniereFenetre = -10  -- heure de la dernière fenêtre montrée
local survolVu = {}          -- [id] = heure du dernier survol constaté ; nil : élément non montré
local survolMinimap = false  -- la souris tient la minimap affichée
local toujours = {}          -- [cadre] = true : gardé visible par un choix « toujours »
local lectureFormePrevue = false
local crochetsPoses = false
local observateurs = {}

-- Une valeur secrète ne se compare pas : on la teste avant tout usage.
local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

-- true ou false ; `siSecret` quand la valeur est illisible.
local function booleen(valeur, siSecret)
	if secret(valeur) then return siSecret end
	return valeur == true
end

function S.Reglages()
	if not reglages or ZantDB[ID] ~= reglages then
		reglages = ns.Reglages(ID, R.Defauts())
		if R.Migrer(reglages) then ns.Debug("situations : réglages mis à niveau (migration " .. R.MIGRATION .. ")") end
		R.Visibles(reglages)
		reglages.distanceZoom = R.Distance(reglages.distanceZoom)
		reglages.delaiCombat = R.Delai(reglages.delaiCombat)
		reglages.bandes = R.Bandes(reglages.bandes)
		reglages.chat.duree = R.DureeChat(reglages.chat.duree)
		reglages.fleches = R.Fleches(reglages.fleches)
		reglages.reposDelai = R.DelaiImmobile(reglages.reposDelai)
	end
	return reglages
end

-- Le congé survit à la déconnexion (bug du test 0.6.0 : « je quitte le jeu en ayant éteint le
-- mode cinéma, je me reconnecte, il est allumé »). Rien ne retenait « allumé » d'une séance à
-- l'autre ; ce qui rallumait le mode, c'est un déclencheur automatique encore vrai (« noté
-- absent », que Virgile avait mis sur Oui) alors que le congé donné par la touche (« éteint
-- tant que cette absence dure ») n'était qu'en mémoire : perdu à la déconnexion, au /reload et
-- à chaque écran de chargement. Il est maintenant enregistré, par personnage, et relu à
-- l'activation ; il tombe comme avant dès que la situation congédiée cesse d'elle-même.
-- Rien n'est noté entre le départ du monde et le retour (déconnexion, écran de chargement) : le
-- jeu ne se lit plus correctement à ce moment-là (leçon du 23/11/2026, docs/journal.md), et un
-- « plus absent » lu de travers effacerait le congé juste avant l'enregistrement.
local enSortie = false
local function noterConge()
	if enSortie then return end
	local perso = ns.ReglagesPerso(ID)
	local conge = R.CongeConnu(etat.congediee)
	if perso.conge ~= conge then perso.conge = conge end
end

-- Pour la page et les essais à blanc. Ne pas modifier ces tables.
function S.Etat() return etat end
function S.Contexte() return contexte end

-- Le mode cinéma est-il voulu en ce moment (posé, ou suspendu par un combat et prêt à
-- reprendre) ? C'est ce que montre le gros interrupteur de la page.
function S.Pose()
	if not ns.Actif(ID) then return false end
	return R.Pose(etat, contexte, S.Reglages())
end

-- La page demande à être prévenue quand quelque chose change.
function S.Observer(fonction) observateurs[#observateurs + 1] = fonction end

local function prevenir()
	for _, fonction in ipairs(observateurs) do fonction() end
end

---------------------------------------------------------------------------
-- Lire un cadre qui n'est pas à nous, sans jamais lever d'erreur
---------------------------------------------------------------------------

-- Un cadre sur lequel on a le droit d'appeler des méthodes : ni secret, ni interdit
-- (IsForbidden : SimpleFrameScriptObjectAPIDocumentation.lua:242 ; illisible : interdit).
local function utilisable(cadre)
	if secret(cadre) or type(cadre) ~= "table" then return false end
	if type(cadre.IsForbidden) ~= "function" then return false end
	return not booleen(cadre:IsForbidden(), true)
end

-- IsShown et IsVisible peuvent être secrets (SimpleScriptRegionAPIDocumentation.lua:568 et 582).
local function affiche(cadre)
	return type(cadre.IsShown) == "function" and booleen(cadre:IsShown(), false)
end

local function nomDe(cadre)
	if type(cadre.GetName) ~= "function" then return nil end
	local nom = cadre:GetName()
	if secret(nom) or type(nom) ~= "string" then return nil end
	return nom
end

---------------------------------------------------------------------------
-- Ce qui reste visible pendant le voile : le chat (un moment), la minimap (au choix)
---------------------------------------------------------------------------

-- Les fenêtres de chat, leurs onglets (FloatingChatFrame.lua:66 : CHAT_FRAMES liste leurs noms ;
-- FloatingChatFrame.xml:708-761 : « ChatFrameNTab ») et leur ligne de saisie. La ligne de saisie
-- N'EST PAS un enfant de sa fenêtre : à son chargement elle se pose elle-même sur UIParent
-- (Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:363, « self:SetParent(UIParent) »). Montrer
-- la fenêtre ne suffisait donc pas : la saisie restait invisible (défaut du test 0.4.1). On la
-- trouve par « fenêtre.editBox » (ChatFrameUtil.lua:575 et 581).
local function cadresChat()
	local cadres = {}
	if type(CHAT_FRAMES) ~= "table" then return cadres end
	for _, nom in pairs(CHAT_FRAMES) do
		if type(nom) == "string" then
			local fenetre = _G[nom]
			if type(fenetre) == "table" then
				cadres[#cadres + 1] = fenetre
				local saisie = rawget(fenetre, "editBox") or _G[nom .. "EditBox"]
				if type(saisie) == "table" then cadres[#cadres + 1] = saisie end
			end
			if type(_G[nom .. "Tab"]) == "table" then cadres[#cadres + 1] = _G[nom .. "Tab"] end
		end
	end
	return cadres
end

-- Le chat suit de nouveau le voile, et le minuteur en cours ne compte plus. `sansToucher` :
-- le voile vient de rendre lui-même les cadres, il ne reste qu'à l'oublier.
local function cacherChat(sansToucher)
	generationChat = generationChat + 1
	local cadres = chatMontre
	chatMontre = nil
	if not cadres or sansToucher then return end
	for _, cadre in ipairs(cadres) do V.Remettre(cadre, QUI_CHAT) end
end

-- Virgile est-il en train d'écrire ? (ChatFrameUtil.lua:511 ; SimpleEditBoxAPIDocumentation.lua:408)
local function saisieEnCours()
	if type(ChatFrameUtil) ~= "table" or type(ChatFrameUtil.GetActiveWindow) ~= "function" then return false end
	local boite = ChatFrameUtil.GetActiveWindow()
	if type(boite) ~= "table" or type(boite.HasFocus) ~= "function" then return false end
	return boite:HasFocus() == true
end

-- Montre la fenêtre de chat et sa ligne de saisie seules, puis les laisse s'effacer après le
-- délai réglé. Sans effet hors du voile. Tant que Virgile écrit, le délai repart. Rien n'est
-- écrit en mode debug (un message de chat n'est pas un changement d'état).
local function montrerChat()
	if not ns.Actif(ID) or etat.effets.voile ~= true then return end
	if not chatMontre then
		chatMontre = {}
		for _, cadre in ipairs(cadresChat()) do
			if V.Montrer(cadre, QUI_CHAT) then chatMontre[#chatMontre + 1] = cadre end
		end
	end
	generationChat = generationChat + 1
	local mienne = generationChat
	C_Timer.After(S.Reglages().chat.duree, function()
		if generationChat ~= mienne then return end
		if saisieEnCours() then
			montrerChat()
		else
			cacherChat()
		end
	end)
end

-- Le cadre à montrer pour voir la minimap : l'ancêtre de Minimap posé directement sur UIParent
-- (MinimapCluster d'origine, Blizzard_Minimap/Mainline/Minimap.xml:3 et 56), ou nil.
local function cadreMinimap()
	local cadre = Minimap
	for _ = 1, 8 do
		if type(cadre) ~= "table" or type(cadre.GetParent) ~= "function" then return nil end
		local parent = cadre:GetParent()
		-- GetParent peut rendre une valeur secrète (SimpleObjectAPIDocumentation.lua:34-36).
		if secret(parent) then return nil end
		if parent == UIParent then return cadre end
		cadre = parent
	end
	return nil
end

function S.MinimapDisponible() return cadreMinimap() ~= nil end

-- Le bouton du tiroir de zant (module Minimap) : un bouton sans nom, posé sur UIParent, que
-- son module donne par M.Bouton (zant/modules/Minimap.lua:693 et 974). nil tant que le module
-- ne l'a pas créé, ou s'il n'est pas chargé.
local function boutonTiroir()
	local M = ns.Minimap
	if type(M) ~= "table" or type(M.Bouton) ~= "function" then return nil end
	local bouton = M.Bouton()
	if type(bouton) ~= "table" then return nil end
	return bouton
end

-- Les flèches de guidage vers l'objectif : des cadres d'autres addons, posés sur UIParent, que
-- le voile efface avec le reste. « GearQuestGuide » : la flèche dorée avec la distance et un X
-- (GearQuestForever/Guide.lua:818, 873-899 ; « %d mètres » : GearQuestForever_Languages/frFR.lua:168).
-- On ne touche qu'à « ignorer l'alpha du parent » de ces cadres, rendu par le voile.
local CADRES_OBJECTIF = { "GearQuestGuide" }

local function cadresObjectif()
	local cadres = {}
	for _, nom in ipairs(CADRES_OBJECTIF) do
		local cadre = _G[nom]
		if type(cadre) == "table" and type(cadre.SetIgnoreParentAlpha) == "function" then cadres[#cadres + 1] = cadre end
	end
	return cadres
end

-- Une flèche d'objectif existe-t-elle en ce moment (l'addon est là et a créé son cadre) ?
function S.FlecheObjectifDisponible() return #cadresObjectif() > 0 end

-- La flèche du personnage est dessinée par le jeu dans le cadre Minimap et ne suit pas l'alpha :
-- la seule façon de l'enlever est de cacher ce cadre le temps du voile. Possible seulement si
-- Minimap n'est pas protégé (sinon on ne pourrait pas le réafficher en combat).
function S.FlechePersonnageReglable()
	return type(Minimap) == "table" and V.PeutCacher(Minimap)
end

-- Hors du voile, rien à faire : le voile rend lui-même les cadres une fois l'interface revenue.
-- La minimap est affichée en entier si Virgile l'a réglée sur « toujours », ou tant que la
-- souris la survole (réglée sur « au survol »).
local function appliquerMinimap()
	if etat.effets.voile ~= true then return end
	local r = S.Reglages()
	local entiere = R.ChoixElement(r, "minimap") == R.TOUJOURS or survolMinimap
	local voulues = R.FlechesVoulues(r)
	local cadre = cadreMinimap()
	if cadre then
		if entiere then
			V.Montrer(cadre)
		else
			V.Remettre(cadre)
		end
	end
	if type(Minimap) == "table" then
		if voulues.personnage or entiere then
			V.Reafficher(Minimap)
		else
			V.Cacher(Minimap)
		end
	end
	for _, fleche in ipairs(cadresObjectif()) do
		if voulues.objectif then
			V.Montrer(fleche)
		else
			V.Remettre(fleche)
		end
	end
end

---------------------------------------------------------------------------
-- Les fenêtres : ce qu'on ouvre pendant le mode devient visible seul
---------------------------------------------------------------------------
-- Trois chemins, du plus rapide au plus général :
--  1. ShowUIPanel (panneaux du jeu : personnage, grimoire, quêtes, carte, marchand...) et
--     StaticPopup_Show (confirmations) : le cadre est connu tout de suite, il est montré dans
--     l'appel même ;
--  2. les événements d'interaction (FENETRES) : passage en revue immédiat, puis à l'image
--     suivante ; rien trouvé : toute l'interface revient (comme avant la 0.4.2) ;
--  3. la veille, toutes les 0,2 s : tout cadre posé directement sur UIParent qui passe de caché
--     à affiché est montré (sacs de Baganator, fenêtre et tiroir de zant, fenêtres des addons,
--     butin, menus déroulants). UIParent:GetChildren : SimpleFrameAPIDocumentation.lua:323.
-- Ce qui était déjà affiché quand le mode s'est posé est ignoré (il s'efface avec le reste) ;
-- refermé puis rouvert, il redevient une fenêtre comme une autre.

-- Ce cadre, ou l'un de ses parents, est-il gardé visible (chat, minimap, fenêtre, survol) ?
local function dansCadreMontre(region)
	for _ = 1, PROFONDEUR do
		if not utilisable(region) then return false end
		if V.EstMontre(region) then return true end
		if type(region.GetParent) ~= "function" then return false end
		region = region:GetParent()
	end
	return false
end

local function reserve(cadre)
	-- Le bouton du tiroir suit son propre choix (« toujours », « au survol », « jamais »).
	if cadre == boutonTiroir() then return true end
	local nom = nomDe(cadre)
	if not nom then return false end
	if RESERVES[nom] then return true end
	for _, motif in ipairs(MOTIFS_RESERVES) do
		if nom:find(motif) then return true end
	end
	for _, objectif in ipairs(CADRES_OBJECTIF) do
		if nom == objectif then return true end
	end
	return false
end

-- Garde visible une fenêtre qui vient de s'ouvrir. Renvoie true si elle est montrée. Rien
-- n'est écrit en mode debug : la veille passe ici à chaque fenêtre.
local function montrerFenetre(cadre)
	if not V.Montrer(cadre, QUI_FENETRE) then return false end
	fenetres[cadre] = true
	connus[cadre] = true
	derniereFenetre = GetTime()
	return true
end

---------------------------------------------------------------------------
-- Les infobulles
---------------------------------------------------------------------------
-- Les infobulles du jeu (GameTooltip, ShoppingTooltip1 et 2 pour la comparaison, ItemRefTooltip
-- pour un lien cliqué dans le chat) sont des cadres posés sur UIParent
-- (Blizzard_GameTooltip/Mainline/GameTooltip.xml:239, 240 et 249 ; Blizzard_UIPanels_Game/Mainline/ItemRef.xml:5) :
-- elles s'effacent avec lui. Aucune n'est protégée (pas de « protected » dans ces fichiers ni
-- dans leurs modèles, GameTooltip.xml:4 et 109, Blizzard_SharedXML/SharedTooltipTemplates.xml:95),
-- et SetIgnoreParentAlpha n'est pas une fonction protégée (SimpleFrameAPIDocumentation.lua:1364).
-- On les garde visibles par le voile (V.Montrer), qui mémorise leur valeur d'origine et la rend
-- dès que l'interface revient, combat et arrêt d'urgence compris. Rien d'autre n'est touché :
-- ni leur parent, ni leur place, ni leurs scripts. SetOwner ne change pas le parent : c'est
-- GameTooltip_SetDefaultAnchor qui l'appelle, puis place l'infobulle (SharedTooltipTemplates.lua:87-88).
--
-- Une infobulle (IsObjectType : SimpleFrameScriptObjectAPIDocumentation.lua:257) n'est montrée
-- que si ce qu'elle décrit est lui-même visible. Sinon, survoler une barre invisible ferait
-- surgir du texte au milieu de l'écran. On le sait par son propriétaire (GetOwner, utilisé par
-- le jeu dans Blizzard_ActionBar/Shared/ActionButton.lua:655) :
--  * un cadre ordinaire (un bouton de sac, un buff) : visible s'il est dans une fenêtre montrée,
--    le chat, la minimap ou un élément gardé affiché ;
--  * UIParent : c'est le cas d'un joueur ou d'un monstre survolé dans le décor (le jeu appelle
--    GameTooltip_SetDefaultAnchor(self, UIParent), GameTooltip.xml:28-30), mais aussi de la
--    minimap (Blizzard_Minimap/Mainline/Minimap.lua:280, 300 et 324) et de la barre d'expérience
--    (Blizzard_StatusTrackingBar/Mainline/ExpBarOverrides.lua:30). Le propriétaire ne dit donc
--    rien : on regarde ce qui est sous la souris (GetMouseFoci). Le décor, ou un cadre visible :
--    l'infobulle se voit ; un cadre d'interface resté effacé : non.
-- Ce second cas est le réglage « infobulle » (Oui au départ). Sur Non, il est refusé : c'est
-- le comportement d'avant ce réglage (0.5.1), où seul le premier cas montrait l'infobulle.
-- Regardée à chaque passage de la veille (elle change de propriétaire sans se fermer), et tout
-- de suite pour GameTooltip, quand le jeu lui donne un propriétaire (crochet sur SetOwner).
local function estInfobulle(cadre)
	return type(cadre.IsObjectType) == "function" and booleen(cadre:IsObjectType("GameTooltip"), false)
		and type(cadre.GetOwner) == "function"
end

-- Ce cadre se voit-il à l'écran pendant que l'interface est effacée ? Oui s'il est gardé
-- visible (lui ou un de ses parents), ou s'il ne descend pas de UIParent (rien ne l'efface).
local function resteVisible(region)
	for _ = 1, PROFONDEUR do
		if secret(region) then return false end
		if region == WorldFrame then return true end
		if region == UIParent or not utilisable(region) then return false end
		if V.EstMontre(region) then return true end
		if type(region.GetParent) ~= "function" then return false end
		region = region:GetParent()
		-- Parent illisible (GetParent peut être secret) : on ne compare pas, on répond non.
		if secret(region) then return false end
		if region == nil then return true end
	end
	return false
end

-- La souris est-elle sur le décor ou sur quelque chose de visible ? Un cadre effacé reçoit
-- quand même la souris : c'est lui qu'on écarte. Réponse illisible : oui (le décor).
local function sourisSurDuVisible()
	local regions = GetMouseFoci()
	if secret(regions) or type(regions) ~= "table" then return true end
	for _, region in ipairs(regions) do
		if not secret(region) and not resteVisible(region) then return false end
	end
	return true
end

-- Ce que décrit une infobulle de ce propriétaire est-il visible ?
local function proprietaireVisible(proprietaire)
	local sansCadre = secret(proprietaire) or proprietaire == nil or proprietaire == UIParent or proprietaire == WorldFrame
	if not R.Infobulle(S.Reglages()) then
		-- Sur Non : comme avant, jamais pour le décor.
		return not sansCadre and dansCadreMontre(proprietaire)
	end
	if sansCadre then return sourisSurDuVisible() end
	return resteVisible(proprietaire)
end

local function reglerInfobulle(cadre, visible)
	if visible then
		if V.Montrer(cadre, QUI_INFOBULLE) then infobulles[cadre] = true end
	elseif infobulles[cadre] then
		infobulles[cadre] = nil
		V.Remettre(cadre, QUI_INFOBULLE)
	end
end

local function examinerInfobulle(cadre)
	-- Ouverte comme un panneau du jeu (un lien cliqué dans le chat, ItemRef.lua:21) : c'est une
	-- fenêtre, déjà montrée. Cachée : on la laisse telle quelle, prête à resservir.
	if fenetres[cadre] or not affiche(cadre) then return end
	reglerInfobulle(cadre, proprietaireVisible(cadre:GetOwner()))
end

-- Le jeu vient de donner un propriétaire à GameTooltip (elle n'est pas encore affichée) : la
-- décision est prise tout de suite, sans attendre le regard suivant de la veille.
local function infobulleAttribuee(cadre, proprietaire)
	if not ns.Actif(ID) or etat.effets.voile ~= true then return end
	if not utilisable(cadre) or fenetres[cadre] then return end
	reglerInfobulle(cadre, proprietaireVisible(proprietaire))
end

-- L'infobulle du jeu existe-t-elle sur ce client, et sait-elle rester visible ?
function S.InfobulleDisponible()
	return type(GameTooltip) == "table" and type(GameTooltip.SetIgnoreParentAlpha) == "function"
end

-- `initial` : le mode se pose ; on note ce qui est déjà affiché, sans rien montrer.
local function examiner(cadre, initial)
	if not utilisable(cadre) then return end
	if estInfobulle(cadre) then
		if not initial then examinerInfobulle(cadre) end
		return
	end
	if not affiche(cadre) then
		connus[cadre] = nil
		return
	end
	if connus[cadre] then return end
	connus[cadre] = true
	if initial or reserve(cadre) then return end
	montrerFenetre(cadre)
end

-- Un passage en revue des cadres posés sur UIParent. Borné : au plus MAX_ENFANTS cadres, deux
-- ou trois lectures par cadre, aucune écriture tant que rien ne s'ouvre ni ne se ferme.
local function balayer(initial)
	if etat.effets.voile ~= true then return end
	if type(UIParent.GetChildren) == "function" then
		local enfants = { UIParent:GetChildren() }
		for i = 1, math.min(#enfants, MAX_ENFANTS) do examiner(enfants[i], initial) end
	end
	-- Une fenêtre refermée redevient ordinaire : elle suivra le voile si on la rouvre plus tard
	-- sans que zant le voie (ce qui ne doit pas arriver, mais ne coûterait qu'une fenêtre visible).
	for cadre in pairs(fenetres) do
		if not utilisable(cadre) or not affiche(cadre) then
			fenetres[cadre] = nil
			connus[cadre] = nil
			V.Remettre(cadre, QUI_FENETRE)
		end
	end
end

---------------------------------------------------------------------------
-- Ce qui reste visible : « toujours », ou « au survol » quand la souris passe sur sa zone
---------------------------------------------------------------------------

-- Les cadres d'un élément, cherchés par leur nom à chaque appel : un cadre recréé par son addon
-- (le suivi de Questie) ou apparu après coup est retrouvé au regard suivant.
local function cadresElement(id)
	if id == "chat" then return cadresChat() end
	if id == "minimap" then
		local cadre = cadreMinimap()
		return cadre and { cadre } or {}
	end
	if id == "tiroir" then
		local bouton = boutonTiroir()
		return bouton and type(bouton.SetIgnoreParentAlpha) == "function" and { bouton } or {}
	end
	local cadres = {}
	for _, nom in ipairs(NOMS_ELEMENTS[id] or {}) do
		local cadre = _G[nom]
		if type(cadre) == "table" and type(cadre.SetIgnoreParentAlpha) == "function" then cadres[#cadres + 1] = cadre end
	end
	return cadres
end

-- L'élément existe-t-il sur ce client (au moins un de ses cadres) ?
function S.ElementDisponible(id) return #cadresElement(id) > 0 end

-- « Toujours » : les cadres des éléments réglés ainsi restent visibles dès que l'interface
-- s'efface et tant qu'elle l'est, par le même moyen que le reste (V.Montrer : « ignorer l'alpha
-- du parent », valeur d'origine mémorisée et rendue par le voile). Appelé à chaque évaluation
-- et à chaque regard de la veille ; ne fait une écriture que si quelque chose a changé.
-- SetIgnoreParentAlpha n'est pas une fonction protégée (SimpleFrameAPIDocumentation.lua:1364,
-- sans « IsProtectedFunction », contrairement à Hide, l.687-689) ; de toute façon rien n'est
-- demandé ici en combat : le voile ne se pose pas en combat et se lève à son entrée.
-- La minimap suit son propre chemin (appliquerMinimap), à cause de la flèche du personnage.
local function tenirToujours()
	if etat.effets.voile ~= true or InCombatLockdown() then return end
	local r = S.Reglages()
	local voulus
	for _, element in ipairs(R.ELEMENTS) do
		if element.id ~= "minimap" and R.ChoixElement(r, element.id) == R.TOUJOURS then
			voulus = voulus or {}
			for _, cadre in ipairs(cadresElement(element.id)) do voulus[cadre] = true end
		end
	end
	for cadre in pairs(toujours) do
		if not voulus or not voulus[cadre] then
			toujours[cadre] = nil
			V.Remettre(cadre, QUI_TOUJOURS)
		end
	end
	if not voulus then return end
	for cadre in pairs(voulus) do
		if not toujours[cadre] and V.Montrer(cadre, QUI_TOUJOURS) then toujours[cadre] = true end
	end
end

-- La souris est-elle dans le rectangle de ce cadre ? IsMouseOver compare la position de la
-- souris au rectangle du cadre (quatre marges en argument : SimpleScriptRegionAPIDocumentation.lua:507),
-- que le cadre soit transparent ou non ; il peut être secret. Un cadre caché ne compte pas.
local function sousLaSouris(cadre)
	if not utilisable(cadre) then return false end
	if type(cadre.IsVisible) ~= "function" or type(cadre.IsMouseOver) ~= "function" then return false end
	if not booleen(cadre:IsVisible(), false) then return false end
	return booleen(cadre:IsMouseOver(), false)
end

local function montrerSurvol(id, cadres, montre)
	if id == "minimap" then
		if survolMinimap ~= montre then
			survolMinimap = montre
			appliquerMinimap()
		end
		return
	end
	for _, cadre in ipairs(cadres) do
		if montre then
			V.Montrer(cadre, QUI_SURVOL)
		else
			V.Remettre(cadre, QUI_SURVOL)
		end
	end
end

-- Rien n'est écrit en mode debug : ce regard a lieu cinq fois par seconde.
local function survoler()
	local r = S.Reglages()
	local maintenant = GetTime()
	for _, element in ipairs(R.ELEMENTS) do
		local id = element.id
		local auSurvol = R.ChoixElement(r, id) == R.SURVOL
		if auSurvol or survolVu[id] then
			local cadres = cadresElement(id)
			local dessus = false
			if auSurvol then
				for _, cadre in ipairs(cadres) do
					if sousLaSouris(cadre) then
						dessus = true
						break
					end
				end
			end
			if dessus then
				survolVu[id] = maintenant
				montrerSurvol(id, cadres, true)
			elseif survolVu[id] and (not auSurvol or maintenant - survolVu[id] >= R.SURVOL_DUREE) then
				survolVu[id] = nil
				montrerSurvol(id, cadres, false)
			end
		end
	end
end

---------------------------------------------------------------------------
-- La veille : un seul minuteur, seulement tant que l'interface est effacée
---------------------------------------------------------------------------

-- Tout oublier. Le voile rend lui-même les cadres (dès que l'interface est revenue).
local function finirVeille()
	generationVeille = generationVeille + 1
	fenetres, infobulles, connus, survolVu, toujours = {}, {}, {}, {}, {}
	survolMinimap = false
end

local function lancerVeille()
	finirVeille()
	balayer(true)
	local mienne = generationVeille
	local function regard()
		if generationVeille ~= mienne then return end
		if not ns.Actif(ID) or etat.effets.voile ~= true then return end
		balayer()
		tenirToujours()
		survoler()
		-- Filet : la saisie ouverte sans que le crochet l'ait vue.
		if not chatMontre and saisieEnCours() then montrerChat() end
		C_Timer.After(PERIODE_VEILLE, regard)
	end
	C_Timer.After(PERIODE_VEILLE, regard)
end

---------------------------------------------------------------------------
-- Les effets : poser, retirer
---------------------------------------------------------------------------
function S.ZoomDisponible()
	return type(GetCameraZoom) == "function" and type(CameraZoomIn) == "function" and type(CameraZoomOut) == "function"
end

function S.VueDisponible()
	return type(SetView) == "function" and type(SaveView) == "function" and type(ResetView) == "function"
end

local function distanceCamera()
	local distance = GetCameraZoom()
	if secret(distance) or type(distance) ~= "number" then return nil end
	return distance
end

local function zoomerVers(voulue)
	local actuelle = distanceCamera()
	if not actuelle then return end
	local ecart = voulue - actuelle
	if ecart > 0.1 then
		CameraZoomOut(ecart)
	elseif ecart < -0.1 then
		CameraZoomIn(-ecart)
	end
end

local function rendreZoom()
	if zoomAvant and S.ZoomDisponible() then zoomerVers(zoomAvant) end
	zoomAvant = nil
end

-- Tant que la vue mémorisée est en place, et si Virgile le veut (« cameraLibre »), le « style
-- de suivi » du jeu est tenu sur « jamais » ; il est rendu dès que l'effet se retire.
local function tenirSuivi()
	local enPlace = etat.effets.vue == true or (auRepos and etat.active ~= nil)
	if enPlace and S.Reglages().cameraLibre == true then
		local ok, raison = ns.TenirCVar(ID, CVAR_SUIVI, "0")
		if not ok then ns.Debug("situations : " .. tostring(raison)) end
	else
		ns.LacherCVar(ID, CVAR_SUIVI)
	end
end

local function lacherCamera()
	ns.LacherCVar(ID, CVAR_EPAULE)
	for _, cvar in ipairs(CVARS_CENTRAGE) do ns.LacherCVar(ID, cvar) end
	ns.LacherCVar(ID, CVAR_SUIVI)
end

local poser = {
	voile = function()
		cacherChat(true)
		V.ReglerBandes(S.Reglages().bandes)
		V.Poser()
		lancerVeille()
	end,
	-- La vue mémorisée par Virgile : appliquée UNE fois par pose du mode (même si l'effet est
	-- retiré puis reposé entre deux situations), puis zant ne touche plus à la caméra.
	--
	-- Le blocage rapporté au test 0.4.1 (« une fois en place, je ne peux plus la bouger »).
	-- Ce que le code prouve : SetView n'était appelé qu'une fois par pose, et aucun réglage de
	-- caméra n'était réécrit en boucle (noyau/CVars.lua ne réécrit que si la valeur a changé).
	-- Reste le jeu lui-même. Hypothèse, NON PROUVÉE hors jeu (le moteur n'est pas dans le code
	-- de l'interface) : après SetView, la caméra reste « dans » cette vue, et le style de suivi
	-- (cameraSmoothStyle, tout sauf « jamais ») la ramène vers elle dès que le personnage avance
	-- — or la marche automatique avance sans arrêt, alors qu'« Essayer 5 secondes », à l'arrêt,
	-- laisse la caméra libre. D'où tenirSuivi, débrayable dans la page pour vérifier en jeu.
	vue = function()
		if not S.VueDisponible() then return end
		if not vueAppliquee then
			vueAppliquee = true
			-- Le mode s'allume alors que Virgile est déjà au repos (noté absent, par exemple) :
			-- la caméra va droit à la vue de repos (suivreRepos), sans passer par celle-ci.
			if not R.ReposVoulu(etat, contexte, S.Reglages()) then SetView(VUE) end
		end
		tenirSuivi()
	end,
	epaule = function()
		-- D'abord ce qui bloque la caméra d'épaule, ensuite la caméra d'épaule.
		for _, cvar in ipairs(CVARS_CENTRAGE) do
			local ok, raison = ns.TenirCVar(ID, cvar, "0")
			if not ok then ns.Debug("situations : " .. tostring(raison)) end
		end
		local ok, raison = ns.TenirCVar(ID, CVAR_EPAULE, VALEUR_EPAULE)
		if not ok then ns.Debug("situations : caméra d'épaule impossible, " .. tostring(raison)) end
	end,
	zoom = function()
		if not S.ZoomDisponible() then return end
		zoomAvant = distanceCamera()
		if zoomAvant then zoomerVers(S.Reglages().distanceZoom) end
	end,
}

local retirer = {
	voile = function(immediat)
		finirVeille()
		V.Lever(immediat)
		-- Le voile rend lui-même les cadres gardés visibles, une fois l'interface revenue.
		cacherChat(true)
	end,
	-- Rien n'est forcé à la levée : la caméra reste où Virgile l'a laissée. On ne rend que ce
	-- que zant a lui-même modifié, le style de suivi.
	vue = function() ns.LacherCVar(ID, CVAR_SUIVI) end,
	epaule = lacherCamera,
	zoom = rendreZoom,
}

---------------------------------------------------------------------------
-- Le moteur
---------------------------------------------------------------------------
local function lireContexte()
	contexte.combat = combatVu or InCombatLockdown() == true
	-- Illisible : on suppose le pire (mort), donc tout reste suspendu.
	contexte.mort = mortVue or booleen(UnitIsDeadOrGhost("player"), true)
	contexte.repos = booleen(IsResting(), false)
	contexte.absent = booleen(UnitIsAFK("player"), false)
	contexte.monture = booleen(IsMounted(), false)
end

local function lireForme()
	local forme = GetShapeshiftForm()
	if secret(forme) or type(forme) ~= "number" then return end
	contexte.forme = forme
end

---------------------------------------------------------------------------
-- La vue de repos : la seconde vue mémorisée (vue 4 du jeu)
---------------------------------------------------------------------------
-- Mode cinéma allumé, la caméra la rejoint quand Virgile « est au repos » au sens qu'il a choisi
-- dans la page (noté absent ; immobile depuis N secondes ; zone de repos), par le même appel que
-- pour la première vue : SetView. Quand il revient (plus aucun déclencheur vrai), elle rejoint
-- la première vue, si elle existe. Un appel à chaque passage, jamais en boucle : entre les deux
-- et après, la caméra est libre.
--  * Aller : seulement mode allumé pour de bon (R.ReposVoulu : ni combat, ni mort, ni pause, ni
--    essai, et une vue de repos mémorisée). Mode éteint : rien.
--  * Retour : dès que Virgile revient, même si le mode a été éteint ou suspendu entre-temps
--    (c'est zant qui a déplacé la caméra, c'est à zant de la ramener) ; en combat, le retour
--    attend la fin du combat (aucun appel de caméra en combat).
--  * La douceur du passage d'une vue à l'autre est celle du jeu. NON PROUVÉ hors jeu : rien,
--    dans le code de l'interface, ne dit comment SetView se déplace, et le réglage qui la
--    commanderait (« cameraViewBlendStyle », de mémoire) n'apparaît ni dans
--    _reference/wow-ui-source-forever ni dans les addons installés. zant ne le tient donc pas.
--    Ce qui trancherait : /dump C_CVar.GetCVar("cameraViewBlendStyle"), C_CVar.GetCVarDefault("cameraViewBlendStyle")
local function suivreRepos()
	local r = S.Reglages()
	local change = false
	if not auRepos then
		if S.VueDisponible() and R.ReposVoulu(etat, contexte, r) then
			auRepos, change = true, true
			SetView(VUE_REPOS)
			ns.Debug("situations : vue de repos (" .. tostring(R.ReposDeclenche(contexte, r)) .. ")")
		end
	elseif r.vueReposMemorisee ~= true or R.ReposDeclenche(contexte, r) == nil then
		if not contexte.combat then
			auRepos, change = false, true
			if r.vueMemorisee == true and S.VueDisponible() then SetView(VUE) end
			ns.Debug("situations : fin du repos" .. (r.vueMemorisee == true and ", retour à la vue" or ""))
		end
	end
	-- Le style de suivi : tenu aussi pendant le repos, rendu quand il finit. Hors du repos,
	-- poser.vue et retirer.vue s'en chargent comme avant.
	if change or auRepos then tenirSuivi() end
	return change
end

-- Le personnage se déplace-t-il ? IsPlayerMoving : PlayerScriptDocumentation.lua:1453.
-- Illisible : oui (on ne déclenche rien sur une réponse qu'on ne sait pas lire).
local function enMouvement()
	if type(IsPlayerMoving) ~= "function" then return false end
	return booleen(IsPlayerMoving(), true)
end

-- En vol sur un trajet de griffon, le personnage ne « marche » pas mais il n'est pas au repos
-- (UnitOnTaxi : UnitDocumentation.lua:2570). Illisible : on fait comme s'il volait.
local function enVol()
	local surTrajet = ns.Resoudre("UnitOnTaxi") -- facultative : sans elle, on ne s'en occupe pas
	if type(surTrajet) ~= "function" then return false end
	return booleen(surTrajet("player"), true)
end

local armerImmobile -- définie après le moteur

-- Relit le jeu, demande aux règles quoi faire, et le fait.
-- `immediat` : ce qui est retiré l'est sans fondu.
local function appliquer(immediat)
	lireContexte()
	local nouvel, aPoser, aRetirer = R.Resoudre(etat, contexte, S.Reglages())
	local suspendu = R.Suspendu(contexte)
	local change = nouvel.active ~= etat.active or nouvel.congediee ~= etat.congediee
		or suspendu ~= dernierSuspendu or #aPoser > 0 or #aRetirer > 0
	immediat = immediat or suspendu == "combat" or suspendu == "mort"
	local avant = etat
	etat, dernierSuspendu = nouvel, suspendu
	for _, effet in ipairs(aRetirer) do retirer[effet](immediat) end
	for _, effet in ipairs(aPoser) do
		-- Un effet peut tout faire rendre dans l'appel même (écrire la caméra d'épaule affiche un
		-- avertissement ; s'il ne peut pas être montré seul, S.Visible remplace l'état) : on ne
		-- pose alors plus rien par-dessus.
		if etat ~= nouvel then break end
		poser[effet]()
	end
	-- Le mode est levé : la prochaine pose appliquera de nouveau la vue, une fois.
	if not etat.active then vueAppliquee = false end
	appliquerMinimap()
	tenirToujours()
	-- Le mode vient de s'allumer ou de s'éteindre : les secondes d'immobilité repartent de zéro
	-- (allumer le mode à l'arrêt ne doit pas envoyer tout de suite à la vue de repos). Sauf si
	-- la caméra y est déjà : seul un vrai mouvement met alors fin au repos.
	if (avant.active ~= nil) ~= (etat.active ~= nil) then
		if not auRepos then contexte.immobile = false end
		armerImmobile()
	end
	if suivreRepos() then change = true end
	noterConge()
	-- Première évaluation après une connexion ou un écran de chargement : si un déclencheur
	-- automatique allume le mode, on dit lequel (sinon rien ne l'explique à l'écran).
	if connexion then
		connexion = false
		local cause = etat.active ~= R.MAIN and etat.active ~= contexte.essai and CAUSES_AUTO[etat.active]
		if cause then
			ns.Dire("mode cinéma : allumé tout seul, " .. cause .. ". Ta touche l'éteint. Pour qu'il ne s'allume plus tout seul : page « Mode cinéma », « Réglages avancés ».")
		end
	end
	if change then
		-- Une ligne en mode debug seulement si la situation elle-même a changé.
		local ligne = R.LigneJournal(avant, nouvel)
		if ligne then ns.Debug(ligne) end
		prevenir()
	end
end

local function annulerEssai()
	generationEssai = generationEssai + 1
	contexte.essai = nil
end

local function annulerPause()
	generationPause = generationPause + 1
	contexte.pause = false
end

-- Retire tout, tout de suite, sans passer par les règles. L'interface est visible en sortant,
-- et les réglages de caméra sont lâchés, même si l'état en mémoire était faux. Le mode posé à
-- la main tombe aussi.
local function toutRetirer()
	local effets = etat.effets
	etat = { effets = {} }
	for _, effet in ipairs(R.EFFETS) do
		if effets[effet.id] then retirer[effet.id](true) end
	end
	finirVeille()
	V.Lever(true)
	cacherChat(true)
	lacherCamera()
	vueAppliquee = false
end

local function voileEnCours()
	return etat.effets.voile == true or V.Progres() > 0 or V.Cible() > 0
end

-- Retour forcé : l'interface revient tout de suite, tout est rendu, et la situation en cours
-- est congédiée (elle ne reviendra qu'après avoir cessé d'elle-même) ; un mode posé à la main
-- est levé. Fonctionne aussi module coupé : c'est la commande de secours.
function S.Visible(cause)
	annulerEssai()
	local congediee
	if ns.Actif(ID) then
		lireContexte()
		congediee = R.Candidate(contexte, S.Reglages())
		ns.Debug("situations : tout est rendu (" .. tostring(cause) .. ")")
	end
	toutRetirer()
	etat.congediee = congediee
	noterConge()
	prevenir()
end

-- Compte les secondes sans bouger, seulement quand cela peut servir (R.ImmobileUtile) : un seul
-- minuteur, relancé à chaque arrêt du personnage, annulé au premier pas. Une fois « immobile »,
-- seul un mouvement (ou le déclencheur remis sur Non) le défait.
armerImmobile = function()
	generationImmobile = generationImmobile + 1
	if contexte.immobile or bouge or not ns.Actif(ID) then return end
	local r = S.Reglages()
	if not R.ImmobileUtile(etat, r) then return end
	local mienne = generationImmobile
	C_Timer.After(r.reposDelai, function()
		if generationImmobile ~= mienne or not ns.Actif(ID) then return end
		if not R.ImmobileUtile(etat, S.Reglages()) or enMouvement() or enVol() then return end
		contexte.immobile = true
		appliquer()
	end)
end

local function prevoirEvaluation(delai)
	generationEvaluation = generationEvaluation + 1
	local mienne = generationEvaluation
	C_Timer.After(delai, function()
		if generationEvaluation == mienne and ns.Actif(ID) then appliquer() end
	end)
end

---------------------------------------------------------------------------
-- Détection. Chaque écouteur commence par ns.Actif : un module coupé reste abonné.
---------------------------------------------------------------------------

-- Combat : tout est rendu tout de suite.
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	if not ns.Actif(ID) then return end
	combatVu = true
	annulerEssai()
	appliquer(true)
end)

-- Fin du combat : le mode cinéma ne reprend qu'après le délai réglé (15 secondes au départ).
ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	if not ns.Actif(ID) then return end
	combatVu = false
	annulerPause()
	local delai = S.Reglages().delaiCombat
	if delai > 0 then
		contexte.pause = true
		local mienne = generationPause
		C_Timer.After(delai, function()
			if generationPause ~= mienne then return end
			contexte.pause = false
			if ns.Actif(ID) then appliquer() end
		end)
	end
	appliquer()
end)

-- Mort : pareil.
ns.Ecouter("PLAYER_DEAD", function()
	if not ns.Actif(ID) then return end
	mortVue = true
	annulerEssai()
	appliquer(true)
end)

-- Retour à la vie : l'état « mort » est lu à l'image suivante (au moment de l'événement il
-- n'est pas encore à jour, voir Emotes.lua).
local function vieRevenue()
	C_Timer.After(0, function()
		if not ns.Actif(ID) then return end
		mortVue = false
		appliquer()
	end)
end
ns.Ecouter("PLAYER_ALIVE", vieRevenue)
ns.Ecouter("PLAYER_UNGHOST", vieRevenue)

-- Marche automatique : pas de fonction pour la lire. On suit les appels (sonde, Q17) des trois
-- fonctions des raccourcis du jeu (Blizzard_FrameXML/Bindings_Camelot.xml:83, 86 et 89).
--
-- « Remettre ma vue quand je lance la course automatique » (réglage vueCourse, Oui au départ) :
-- mode cinéma allumé, la course qui DÉMARRE (elle ne tournait pas l'instant d'avant) ramène la
-- caméra à la vue mémorisée, par le même appel que la pose (SetView(VUE)), une seule fois ;
-- ensuite la caméra est de nouveau libre. Rien pendant la course, rien à son arrêt, rien mode
-- éteint (R.RetourVue : l'effet « vue » doit être tenu, ce qui exclut aussi combat, mort et
-- pause). Si c'est cette course qui vient de poser le mode (« Se lancer tout seul »), la pose a
-- déjà appliqué la vue : on ne l'appelle pas deux fois.
local function marcheAuto(lancee)
	if not ns.Actif(ID) then return end
	local demarre = lancee == true and contexte.marcheAuto ~= true
	local dejaAppliquee = vueAppliquee
	contexte.marcheAuto = lancee
	appliquer()
	-- Pas pendant le repos : c'est la fin du repos qui ramènera la caméra (suivreRepos).
	if demarre and dejaAppliquee and vueAppliquee and not auRepos and S.VueDisponible() and R.RetourVue(etat, S.Reglages()) then
		SetView(VUE)
	end
end

-- Le personnage se met en route ou s'arrête (UnitDocumentation.lua:3946 et 3964 ; les deux sont
-- aussi écoutés par QuestieTrace/Modules/Trackers/Position.lua:206-207). Sert au déclencheur
-- « je ne bouge plus depuis N secondes » de la vue de repos. Tourner la caméra ne compte pas.
ns.Ecouter("PLAYER_STARTED_MOVING", function()
	if not ns.Actif(ID) then return end
	bouge = true
	generationImmobile = generationImmobile + 1
	if contexte.immobile then
		contexte.immobile = false
		appliquer()
	end
end)

ns.Ecouter("PLAYER_STOPPED_MOVING", function()
	if not ns.Actif(ID) then return end
	bouge = false
	armerImmobile()
end)

-- Garde-fou : quand on arrête la marche automatique en avançant à la main, aucun appel
-- n'arrive ; le premier arrêt du personnage remet les choses d'aplomb. On ne lit pas la
-- vitesse ici (elle est fausse à cet instant, et peut être secrète).
ns.Ecouter("PLAYER_STOPPED_MOVING", function()
	if not ns.Actif(ID) or not contexte.marcheAuto then return end
	contexte.marcheAuto = false
	appliquer()
end)

ns.Ecouter("PLAYER_UPDATE_RESTING", function()
	if not ns.Actif(ID) then return end
	appliquer()
end)

-- Arrive aussi pour les autres joueurs : on ne garde que le nôtre.
ns.Ecouter("PLAYER_FLAGS_CHANGED", function(unite)
	if not ns.Actif(ID) then return end
	if secret(unite) or unite ~= "player" then return end
	appliquer()
end)

ns.Ecouter("PLAYER_MOUNT_DISPLAY_CHANGED", function()
	if not ns.Actif(ID) then return end
	appliquer()
end)

-- Arrive 2 à 4 fois par changement de forme, avec des valeurs de passage : on lit une seule
-- fois, à l'image suivante.
ns.Ecouter("UPDATE_SHAPESHIFT_FORM", function()
	if not ns.Actif(ID) or lectureFormePrevue then return end
	lectureFormePrevue = true
	C_Timer.After(0, function()
		lectureFormePrevue = false
		if not ns.Actif(ID) then return end
		lireForme()
		appliquer()
	end)
end)

-- Départ du monde (déconnexion, écran de chargement ; SystemDocumentation.lua:147, déjà écouté
-- par Chronique) : le congé enregistré ne bouge plus jusqu'au retour.
ns.Ecouter("PLAYER_LEAVING_WORLD", function() enSortie = true end)

-- Changement de monde (connexion, écran de chargement) : tout est rendu tout de suite, puis
-- on regarde à nouveau la situation un peu plus tard. Un mode posé à la main ne survit pas à
-- un écran de chargement : il faut le redemander.
ns.Ecouter("PLAYER_ENTERING_WORLD", function()
	enSortie = false
	if not ns.Actif(ID) then return end
	annulerEssai()
	annulerPause()
	contexte.marcheAuto = false
	combatVu, mortVue = false, false
	-- Le congé donné par la touche, lui, survit : il ne tombe que si la situation congédiée a
	-- cessé (R.Resoudre le vérifie à l'évaluation qui suit). On reprend celui qui est
	-- enregistré : il n'a pas pu être effacé pendant l'écran de chargement (noterConge).
	toutRetirer()
	etat.congediee = R.CongeConnu(ns.ReglagesPerso(ID).conge)
	-- La caméra repart de là où le jeu la met : plus de retour de vue de repos en attente.
	auRepos, contexte.immobile, bouge = false, false, enMouvement()
	generationImmobile = generationImmobile + 1
	connexion = true
	prevenir()
	prevoirEvaluation(DELAI_MONDE)
end)

-- Messages de chat : seule la fenêtre de chat réapparaît, pour les familles cochées. On ne lit
-- du message que le numéro de canal de zone (7e argument de CHAT_MSG_CHANNEL, jamais secret :
-- ChatInfoDocumentation.lua:1183), et on le teste quand même.
for _, evenement in ipairs(R.EvenementsChat()) do
	ns.Ecouter(evenement, function(...)
		if not ns.Actif(ID) or etat.effets.voile ~= true then return end
		local canalZone
		if evenement == "CHAT_MSG_CHANNEL" then
			canalZone = select(7, ...)
			if secret(canalZone) or type(canalZone) ~= "number" then canalZone = nil end
		end
		if R.ChatDeclenche(evenement, canalZone, S.Reglages()) then montrerChat() end
	end)
end

---------------------------------------------------------------------------
-- Sécurité pendant le voile : une fenêtre s'ouvre, on clique sur l'interface
---------------------------------------------------------------------------

-- Le voile est-il posé pour de bon ? Renvoie false après avoir tout rendu d'un coup s'il était
-- seulement en train de revenir (la fenêtre qui s'ouvre n'attend pas la fin du fondu).
local function voileTenu()
	if not ns.Actif(ID) or not voileEnCours() then return false end
	if etat.effets.voile == true then return true end
	V.Lever(true)
	return false
end

-- Une fenêtre d'interaction s'ouvre. On la cherche tout de suite, puis à l'image suivante
-- (selon l'ordre des écouteurs, le jeu ne l'a pas forcément encore affichée). Introuvable :
-- toute l'interface revient, et le mode est congédié.
for _, evenement in ipairs(FENETRES) do
	ns.Ecouter(evenement, function()
		if not voileTenu() then return end
		local depuis = GetTime() - MARGE_FENETRE
		balayer()
		if derniereFenetre >= depuis then return end
		C_Timer.After(0, function()
			if not ns.Actif(ID) or etat.effets.voile ~= true then return end
			balayer()
			if derniereFenetre >= depuis or SANS_REPLI[evenement] then return end
			S.Visible("une fenêtre s'ouvre et zant ne la trouve pas (" .. evenement .. ")")
		end)
	end)
end

for _, evenement in ipairs(TOUT_REND) do
	ns.Ecouter(evenement, function()
		if not ns.Actif(ID) or not voileEnCours() then return end
		S.Visible("une cinématique commence")
	end)
end

-- Un panneau du jeu (personnage, grimoire, carte, marchand...) : ShowUIPanel reçoit le cadre
-- (UIParentPanelManager.lua:871) ; il est montré seul dans l'appel même.
local function panneauOuvert(cadre)
	if not voileTenu() then return end
	if not utilisable(cadre) or not affiche(cadre) then return end
	if not montrerFenetre(cadre) then S.Visible("un panneau du jeu s'ouvre") end
end

-- Un clic dans le décor (tourner la caméra, diriger le personnage), dans une fenêtre ouverte
-- pendant le mode, dans le chat, sur la minimap ou sur un élément survolé quand ils sont
-- affichés, ne lève pas le voile ; un clic sur un élément d'interface resté invisible le lève
-- (réglable : « clicRend »).
ns.Ecouter("GLOBAL_MOUSE_DOWN", function()
	if not ns.Actif(ID) or not voileEnCours() then return end
	if S.Reglages().clicRend ~= true then return end
	local regions = GetMouseFoci()
	if secret(regions) or type(regions) ~= "table" then return end
	-- Ce qui vient de s'ouvrir (un menu déroulant, par exemple) est d'abord reconnu.
	balayer()
	-- Même question que pour les infobulles (resteVisible) : ce qui ne descend pas de UIParent
	-- (le décor, une barre de nom, un cadre d'addon sans parent) se voit pendant le voile, un
	-- clic dessus ne rend donc rien. Une région illisible est prise pour le décor.
	for _, region in ipairs(regions) do
		if not secret(region) and not resteVisible(region) then
			S.Visible("clic sur l'interface")
			return
		end
	end
end)

-- Une confirmation s'affiche : elle devient visible seule, tout de suite. On montre toutes les
-- confirmations affichées (StaticPopup_ForEachShownDialog, Blizzard_StaticPopup/StaticPopup.lua:187) ;
-- si la fonction manque ou si une confirmation ne peut pas être montrée, toute l'interface revient.
-- L'avertissement « fonction expérimentale » (EXPERIMENTAL_CVAR_WARNING, GameDialogDefs.lua:3221)
-- que provoque notre écriture de la caméra d'épaule est traité comme les autres : montré seul,
-- c'est Virgile qui clique. zant ne le referme plus : StaticPopup_Hide appelé d'ici ferait
-- tourner StaticPopup_OnHide (StaticPopup.lua:450-462 et 630-664, qui réécrit la liste des
-- confirmations affichées) dans une exécution salie par zant, au risque de bloquer plus tard
-- une confirmation du jeu (même famille que le bug du 23/11/2026, docs/journal.md).
local function confirmationAffichee()
	if not voileTenu() then return end
	if type(StaticPopup_ForEachShownDialog) ~= "function" then
		S.Visible("une confirmation s'affiche")
		return
	end
	local affichees, montrees = 0, 0
	StaticPopup_ForEachShownDialog(function(dialogue)
		affichees = affichees + 1
		if utilisable(dialogue) and montrerFenetre(dialogue) then montrees = montrees + 1 end
	end)
	if montrees < affichees then S.Visible("une confirmation s'affiche et zant ne peut pas la montrer seule") end
end

-- Posés une seule fois, à la première activation : un module jamais activé ne pose rien.
local function poserCrochets()
	if crochetsPoses then return end
	crochetsPoses = true
	hooksecurefunc("ToggleAutoRun", function() marcheAuto(not contexte.marcheAuto) end)
	hooksecurefunc("StartAutoRun", function() marcheAuto(true) end)
	hooksecurefunc("StopAutoRun", function() marcheAuto(false) end)
	hooksecurefunc("StaticPopup_Show", confirmationAffichee)
	if type(ShowUIPanel) == "function" then hooksecurefunc("ShowUIPanel", panneauOuvert) end
	-- L'infobulle du jeu : décidée dès que le jeu lui donne un propriétaire. Crochet après coup
	-- sur une méthode de GameTooltip, comme le jeu le fait lui-même
	-- (Blizzard_PTRFeedback/Blizzard_PTRFeedback_Tooltips.lua:30-32) ; SetOwner n'est pas remplacée.
	if type(GameTooltip) == "table" and type(GameTooltip.SetOwner) == "function" then
		hooksecurefunc(GameTooltip, "SetOwner", infobulleAttribuee)
	end
	-- Ligne de saisie du chat : le chat et sa ligne de saisie réapparaissent seuls. Tous les
	-- appels du jeu passent par la table (ChatFrameUtil.lua:489, 527, 938 ; ChatFrameEditBox.lua:408) ;
	-- l'ancien nom ChatEdit_ActivateChat n'est qu'un alias (Deprecated_ChatFrame.lua:32).
	if type(ChatFrameUtil) == "table" and type(ChatFrameUtil.ActivateChat) == "function" then
		hooksecurefunc(ChatFrameUtil, "ActivateChat", function() montrerChat() end)
	end
end

---------------------------------------------------------------------------
-- Choix de Virgile (page « Mode cinéma », raccourcis clavier) : enregistrés, appliqués tout de suite
---------------------------------------------------------------------------
local function reappliquer()
	if ns.Actif(ID) then appliquer() end
	prevenir()
end

local function moduleCoupe()
	if ns.Actif(ID) then return false end
	ns.Dire("mode cinéma : le module est désactivé (page « Réglages et santé »).")
	return true
end

-- Le raccourci : montre ou cache le mode cinéma tout de suite, partout (même à l'arrêt). Sans
-- argument : bascule. Renvoie true si le mode est maintenant voulu. En combat, rien ne se
-- pose : le mode attend la fin du combat et le délai de reprise.
function S.Basculer(pose)
	if moduleCoupe() then return false end
	lireContexte()
	local r = S.Reglages()
	if pose ~= nil and (pose and true or false) == R.Pose(etat, contexte, r) then
		prevenir()
		return pose and true or false
	end
	annulerEssai()
	local main, congediee, voulu = R.Appui(etat, contexte, r)
	etat.main, etat.congediee = main, congediee
	if voulu then
		-- Virgile vient de le demander : pas d'attente d'après combat.
		annulerPause()
		ns.Dire("mode cinéma : allumé" .. (ATTENTES[R.Suspendu(contexte)] or "."))
	elseif congediee == R.PRINCIPALE then
		ns.Dire("mode cinéma : éteint jusqu'à la fin de cette marche automatique.")
	else
		ns.Dire("mode cinéma : éteint.")
	end
	reappliquer()
	return voulu
end

-- « Se lancer tout seul avec la marche automatique » (réglages avancés, « non » au départ) :
-- sur « non », la marche automatique ne pose rien, ni bandes, ni caméra, ni interface effacée.
function S.ReglerAuto(actif)
	S.Reglages().situations[R.PRINCIPALE].active = actif and true or false
	reappliquer()
end

-- Ce qui reste visible quand l'interface est effacée : « toujours », « survol » ou « jamais »
-- pour un élément de R.ELEMENTS. Appliqué tout de suite si l'interface est effacée (un élément
-- qui n'est plus « au survol » s'efface au regard suivant de la veille). Renvoie le choix retenu.
function S.ReglerVisible(id, choix)
	local retenu = R.ReglerVisible(S.Reglages(), id, choix)
	reappliquer()
	return retenu
end

-- « L'infobulle au passage de la souris » : Oui ou Non. Pris en compte à l'infobulle suivante
-- (et au regard suivant de la veille pour celle qui est affichée).
function S.ReglerInfobulle(oui)
	S.Reglages().infobulle = oui and true or false
	reappliquer()
	return reglages.infobulle
end

-- Le raccourci de la minimap (/zant cinema carte) : il la fait passer sur « toujours » ; l'appui
-- suivant la remet comme elle était (« au survol » ou « jamais »). Sans argument : bascule.
-- Renvoie true si la minimap est maintenant sur « toujours ».
function S.ReglerMinimap(visible)
	if moduleCoupe() then return false end
	local choix = R.BasculerMinimap(S.Reglages(), visible)
	if choix == R.TOUJOURS then
		ns.Dire("mode cinéma : minimap affichée, même quand l'interface est effacée.")
	elseif choix == R.SURVOL then
		ns.Dire("mode cinéma : minimap cachée, sauf quand la souris passe dessus.")
	else
		ns.Dire("mode cinéma : minimap cachée.")
	end
	reappliquer()
	return choix == R.TOUJOURS
end

-- Minimap cachée : quelles flèches restent visibles (« personnage », « objectif », « deux »,
-- « aucune »). Appliqué tout de suite si l'interface est effacée.
function S.ReglerFleches(choix)
	S.Reglages().fleches = R.Fleches(choix)
	reappliquer()
	return reglages.fleches
end

function S.ReglerSituation(id, active)
	S.Reglages().situations[id].active = active and true or false
	reappliquer()
end

function S.ReglerEffet(id, effet, coche)
	S.Reglages().situations[id].effets[effet] = coche and true or false
	reappliquer()
end

-- « Laisser la caméra libre une fois en place » : voir poser.vue.
function S.ReglerCameraLibre(libre)
	S.Reglages().cameraLibre = libre and true or false
	if ns.Actif(ID) then tenirSuivi() end
	prevenir()
end

-- « Remettre ma vue quand je lance la course automatique » : Oui ou Non. Vaut pour le prochain
-- départ en course ; ne déplace rien sur le moment.
function S.ReglerVueCourse(oui)
	S.Reglages().vueCourse = oui and true or false
	prevenir()
	return reglages.vueCourse
end

-- Accord, donné une fois, pour la caméra d'épaule (fonction expérimentale du jeu, qui affiche
-- son avertissement à chaque écriture ; zant ne le referme pas).
function S.DonnerAccord(accord)
	S.Reglages().accordCamera = accord and true or false
	reappliquer()
end

function S.ReglerDistance(metres)
	S.Reglages().distanceZoom = R.Distance(metres)
	prevenir()
	return reglages.distanceZoom
end

-- Secondes entre la fin d'un combat et la reprise. Vaut pour le prochain combat.
function S.ReglerDelai(secondes)
	S.Reglages().delaiCombat = R.Delai(secondes)
	prevenir()
	return reglages.delaiCombat
end

-- Épaisseur des bandes noires, en centièmes de la hauteur de l'écran. Visible tout de suite.
function S.ReglerBandes(centiemes)
	S.Reglages().bandes = R.Bandes(centiemes)
	V.ReglerBandes(reglages.bandes)
	prevenir()
	return reglages.bandes
end

function S.ReglerDureeChat(secondes)
	S.Reglages().chat.duree = R.DureeChat(secondes)
	prevenir()
	return reglages.chat.duree
end

function S.ReglerFamilleChat(famille, coche)
	S.Reglages().chat.familles[famille] = coche and true or false
	prevenir()
end

function S.ReglerClic(rend)
	S.Reglages().clicRend = rend and true or false
	prevenir()
end

-- Enregistre la position et l'angle actuels de la caméra dans la vue 5 du jeu. Ce qui s'y
-- trouvait est remplacé : seulement sur un clic de Virgile, et la page le dit. La caméra n'est
-- pas déplacée : si le mode est posé, la nouvelle vue servira à la prochaine pose.
function S.MemoriserVue()
	if not S.VueDisponible() then
		ns.Dire("mode cinéma : ce client ne sait pas mémoriser une vue.")
		return false
	end
	SaveView(VUE)
	S.Reglages().vueMemorisee = true
	-- La caméra est déjà à cette vue : inutile de la lui faire rejoindre si le mode est posé.
	if etat.active then vueAppliquee = true end
	ns.Dire("mode cinéma : vue actuelle mémorisée (vue " .. VUE .. " du jeu).")
	reappliquer()
	return true
end

-- Oublie la vue : la vue 5 du jeu retrouve sa valeur d'usine.
function S.OublierVue()
	if S.VueDisponible() then ResetView(VUE) end
	S.Reglages().vueMemorisee = false
	ns.Dire("mode cinéma : vue oubliée (la vue " .. VUE .. " du jeu est remise à sa valeur d'origine).")
	reappliquer()
end

-- Enregistre la position et l'angle actuels de la caméra dans la vue 4 du jeu : « ma vue de
-- repos ». Ce qui s'y trouvait est remplacé : seulement sur un clic de Virgile, et la page le
-- dit. La caméra n'est pas déplacée.
function S.MemoriserVueRepos()
	if not S.VueDisponible() then
		ns.Dire("mode cinéma : ce client ne sait pas mémoriser une vue.")
		return false
	end
	SaveView(VUE_REPOS)
	local r = S.Reglages()
	r.vueReposMemorisee = true
	-- Déjà au repos, mode allumé : la caméra y est, inutile de la lui faire rejoindre.
	if ns.Actif(ID) and R.ReposVoulu(etat, contexte, r) then auRepos = true end
	ns.Dire("mode cinéma : vue de repos mémorisée (vue " .. VUE_REPOS .. " du jeu).")
	if ns.Actif(ID) then armerImmobile() end
	reappliquer()
	return true
end

-- Oublie la vue de repos : la vue 4 du jeu retrouve sa valeur d'usine. La caméra ne bouge pas.
function S.OublierVueRepos()
	if S.VueDisponible() then ResetView(VUE_REPOS) end
	S.Reglages().vueReposMemorisee = false
	auRepos, contexte.immobile = false, false
	generationImmobile = generationImmobile + 1
	ns.Dire("mode cinéma : vue de repos oubliée (la vue " .. VUE_REPOS .. " du jeu est remise à sa valeur d'origine).")
	reappliquer()
end

-- « Essayer » : la caméra rejoint tout de suite la vue demandée (`repos` vrai : la vue de repos ;
-- sinon la première), puis elle est libre. Hors combat seulement. Marche mode éteint : c'est
-- un clic de Virgile, pour voir ce qu'il a mémorisé et comment la caméra s'y rend.
function S.EssayerVue(repos)
	if not S.VueDisponible() then
		ns.Dire("mode cinéma : ce client ne sait pas mémoriser une vue.")
		return false
	end
	local r = S.Reglages()
	local memorisee = r.vueMemorisee
	if repos then memorisee = r.vueReposMemorisee end
	if memorisee ~= true then
		ns.Dire("mode cinéma : rien à essayer, cette vue n'est pas encore mémorisée.")
		return false
	end
	if combatVu or InCombatLockdown() then
		ns.Dire("mode cinéma : essai impossible, pas en combat.")
		return false
	end
	SetView(repos and VUE_REPOS or VUE)
	return true
end

-- Quand rejoindre la vue de repos : `id` de R.DECLENCHEURS_REPOS (« absent », « immobile »,
-- « zone »), Oui ou Non. Pris en compte tout de suite. Renvoie le choix retenu.
function S.ReglerRepos(id, oui)
	local r = S.Reglages()
	for _, declencheur in ipairs(R.DECLENCHEURS_REPOS) do
		if declencheur.id == id then r[declencheur.reglage] = oui and true or false end
	end
	if id == "immobile" and ns.Actif(ID) then
		if not oui then contexte.immobile = false end
		armerImmobile()
	end
	reappliquer()
	return R.ReposActif(r, id)
end

-- Les mêmes, un par réglage : pour la page Profils, qui appelle S.Regler<Nom>(valeur).
function S.ReglerReposAbsent(oui) return S.ReglerRepos("absent", oui) end
function S.ReglerReposImmobile(oui) return S.ReglerRepos("immobile", oui) end
function S.ReglerReposZone(oui) return S.ReglerRepos("zone", oui) end

-- Secondes sans bouger avant la vue de repos. Le compte en cours repart de zéro.
function S.ReglerReposDelai(secondes)
	S.Reglages().reposDelai = R.DelaiImmobile(secondes)
	if ns.Actif(ID) then armerImmobile() end
	prevenir()
	return reglages.reposDelai
end

-- La caméra est-elle à la vue de repos, envoyée par zant ? Pour la page.
function S.AuRepos() return auRepos end

-- Applique une situation pendant 5 secondes, puis rend tout. Hors combat seulement.
function S.Essayer(id)
	if not ns.Actif(ID) then
		ns.Dire("mode cinéma : le module est désactivé.")
		return false
	end
	if not R.Situation(id) then return false end
	lireContexte()
	local suspendu = R.Suspendu(contexte)
	if RAISONS[suspendu] then
		ns.Dire("mode cinéma : essai impossible, " .. RAISONS[suspendu] .. ".")
		return false
	end
	annulerEssai()
	local mienne = generationEssai
	contexte.essai = id
	appliquer()
	C_Timer.After(DUREE_ESSAI, function()
		if generationEssai ~= mienne then return end
		contexte.essai = nil
		if ns.Actif(ID) then appliquer() end
	end)
	return true
end

---------------------------------------------------------------------------
-- Module et commandes
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Mode cinéma",
	description = "Une touche (ou /zant cinema) allume le mode cinéma : l'interface s'efface en douceur, deux bandes noires apparaissent et la caméra rejoint une fois ta vue mémorisée, n'importe où. Éteint, rien ne se passe. Tu choisis ce qui reste visible (chat, minimap, buffs, suivi des quêtes...) ; les fenêtres que tu ouvres restent utilisables. Tout revient tout de suite en combat, à la mort, ou avec /zant visible.",
	defaut = false,
	remplace = { "Cinematic" },
	activer = function()
		for _, nom in ipairs(REQUIS) do
			if ns.Resoudre(nom) == nil then return false, "absent du jeu : " .. nom end
		end
		S.Reglages()
		poserCrochets()
		-- Rien d'« allumé » ne se relit d'une séance à l'autre : seulement le congé (noterConge).
		etat = { effets = {}, congediee = R.CongeConnu(ns.ReglagesPerso(ID).conge) }
		contexte.marcheAuto, contexte.essai = false, nil
		contexte.immobile, auRepos, bouge = false, false, enMouvement()
		generationImmobile = generationImmobile + 1
		combatVu, mortVue = false, false
		vueAppliquee = false
		annulerPause()
		finirVeille()
		cacherChat(true)
		lireForme()
		-- À l'image suivante : à la connexion, PLAYER_ENTERING_WORLD passe d'abord.
		prevoirEvaluation(0)
		return true
	end,
	desactiver = function()
		annulerEssai()
		annulerPause()
		generationEvaluation = generationEvaluation + 1
		generationImmobile = generationImmobile + 1
		toutRetirer()
		auRepos, contexte.immobile = false, false
		noterConge()
		prevenir()
	end,
})

ns.Commande("visible", function()
	S.Visible("commande /zant visible")
	ns.Dire("interface rendue visible, réglages de caméra rendus.")
end, "/zant visible : rend tout de suite l'interface et la caméra, si le mode cinéma les a changées")

-- /zant cinema : montre ou cache le mode cinéma. /zant cinema carte : la minimap seule.
-- Les deux raccourcis clavier passent par ici.
ns.Commande("cinema", function(suite)
	local mot = strtrim(suite or ""):lower()
	if mot == "carte" or mot == "minimap" then
		S.ReglerMinimap()
	else
		S.Basculer()
	end
end, "/zant cinema : allume ou éteint le mode cinéma, tout de suite et partout (/zant cinema carte : garde la minimap affichée quand l'interface est effacée, ou la remet comme avant)")
