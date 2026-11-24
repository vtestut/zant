-- zant, module Pêche : une seule touche pour équiper la canne, lancer la ligne et la relever.
--   * Lancer : la touche choisie dans les raccourcis du jeu clique un bouton sécurisé caché
--     (ZantBoutonPeche, seule globale du module) qui lance le sort Pêche.
--   * Canne : si elle n'est pas en main, le même appui l'équipe (macro « /equip sac case » armée
--     sur le bouton sécurisé) et retient l'arme qu'elle remplace ; l'appui suivant lance.
--   * Reprendre l'arme : une deuxième liaison des raccourcis du jeu (« Pêche : reprendre mon
--     arme », clic droit du même bouton) remet l'arme retenue (main droite, et main gauche s'il
--     y en avait une) et termine le mode pêche. Le bouton existe dès l'activation du module :
--     cette touche marche à tout moment hors combat. L'ancien « Maj + la touche » (liaison de
--     remplacement posée par le module) n'a jamais marché en jeu (tests 0.4.0 et 0.4.1) : il
--     est retiré, la combinaison est rendue au jeu.
--   * Arme retenue : la dernière tenue en main. Elle est relue à l'activation et à chaque
--     changement d'équipement (pas seulement quand la touche équipe la canne), et se corrige
--     à la main dans la page Pêche (P.RetenirArmes, P.OublierArmes).
--   * Relever : pendant la canalisation, la même touche passe sur l'action du jeu
--     « interagir avec la cible » (ciblage doux du bouchon), puis revient au lancer.
--   * Mode pêche : du premier lancer jusqu'à un délai sans activité, le ciblage doux et le son
--     sont réglés par ns.TenirCVar, puis rendus.
--   * Ramassage automatique du butin de pêche, statistiques.
--   * Mode debug (/zant debug) : un relevé de chaque appui est rangé dans ZantDB.peche.journal.
-- Risque numéro un : une touche qui reste détournée. Donc un seul propriétaire de liaisons,
-- une seule fonction qui les pose (`synchroniser`, qui repart toujours de l'état voulu), rien
-- en combat, et un minuteur de secours. Le bouton n'est armé que le temps d'un clic : PreClick
-- l'arme, PostClick le désarme. Les règles sont dans PecheRegles.lua.
-- Remplace Better Fishing et SBF (version réduite : ni leurre, ni tenue, ni double clic).
local _, ns = ...

local R = ns.PecheRegles
local P = {}
ns.Peche = P

local ID = "peche"
local NOM_BOUTON = "ZantBoutonPeche"
-- Nom de la liaison déclarée dans Bindings.xml : c'est là que Virgile choisit sa touche.
local LIAISON = "CLICK " .. NOM_BOUTON .. ":LeftButton"
-- Deuxième liaison de Bindings.xml : « Pêche : reprendre mon arme ». Le jeu clique lui-même le
-- bouton avec le bouton droit ; le module ne pose rien pour elle.
local LIAISON_ARME = "CLICK " .. NOM_BOUTON .. ":RightButton"
local DEFAUTS = { son = true, ramassage = true, equiper = true, delai = R.DELAI_DEFAUT, journal = {} }
local DEFAUTS_PERSO = { lancers = 0, prises = 0 }

local reglages, perso
local bouton            -- le bouton sécurisé, créé à la première activation (hors combat)
local proprietaire      -- le seul cadre au nom duquel le module pose des liaisons
local marche = false    -- le module est activé (ns.Actif n'est vrai qu'après le retour de `activer`)
local combat = false    -- entre PLAYER_REGEN_DISABLED et PLAYER_REGEN_ENABLED
local canalisation = false
local generationCanal = 0   -- un vieux minuteur de secours ne touche à rien
local debutCanal = 0        -- GetTime() au début de la canalisation, pour le relevé
local appuisCanal = 0       -- appuis vus pendant la canalisation (relevé, mode debug)
local veilleCanal, touchesCanal = {}, {} -- lecture de la touche pendant la canalisation (relevé)
local modePeche = false
local generationMode = 0
local actionPosee           -- "lancer", "relever" ou nil : ce que les liaisons font en ce moment
local signature = ""        -- action et touches posées
local clicsPoses            -- "AnyDown" ou "AnyUp"
local enSynchro, synchroEnAttente = false, false
local attente = 0           -- essais d'attente du relâchement de la touche
local butinCompte = false   -- une prise par fenêtre de butin
local session = { lancers = 0, prises = 0 }
local messages = {}

-- Une valeur secrète ne se compare pas : on la teste avant tout usage.
local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

-- true ou false ; nil si la valeur est illisible.
local function lireBool(valeur)
	if secret(valeur) then return nil end
	return valeur == true
end

function P.Reglages()
	if not reglages or ZantDB[ID] ~= reglages then reglages = ns.Reglages(ID, DEFAUTS) end
	return reglages
end

local function lirePerso()
	if not perso or ZantCharDB[ID] ~= perso then perso = ns.ReglagesPerso(ID, DEFAUTS_PERSO) end
	return perso
end

local function direRare(code, texte)
	if R.PeutDire(messages, code, GetTime(), R.INTERVALLE_MESSAGES) then ns.Dire("pêche : " .. texte) end
end

---------------------------------------------------------------------------
-- Relevé de diagnostic (mode debug seulement), relu hors du jeu dans ZantDB.peche.journal
---------------------------------------------------------------------------
local function enDebug()
	return ZantDB ~= nil and ZantDB.debug == true
end

local function ouiNon(valeur)
	if valeur == nil then return "illisible" end
	return valeur and "oui" or "non"
end

-- Ce que le jeu visait au moment de l'appui : cible douce (le bouchon doit en être une pour
-- que « interagir » le relève) et cible dure (l'action du jeu vise "anyinteract").
local function contexte()
	local guid = UnitGUID("softinteract")
	local douce = secret(guid) and "illisible" or R.SorteGUID(guid)
	return "cible douce " .. douce .. ", cible dure " .. ouiNon(lireBool(UnitExists("target")))
end

local function noter(texte, avecContexte)
	if not enDebug() then return end
	if avecContexte then texte = texte .. " ; " .. contexte() end
	R.Noter(P.Reglages().journal, date("%H:%M:%S") .. " " .. texte, R.JOURNAL_MAX)
end

local function depuis()
	return ("+%.1f s"):format(GetTime() - debutCanal)
end

---------------------------------------------------------------------------
-- Lecture de l'état du jeu
---------------------------------------------------------------------------
local function rangConnu()
	return R.RangConnu(function(id) return lireBool(C_SpellBook.IsSpellKnown(id)) end)
end

local function estCanneID(itemID)
	local _, _, _, _, _, classe, sousClasse = C_Item.GetItemInfoInstant(itemID)
	if secret(classe) or secret(sousClasse) then return nil end
	return R.EstCanne(classe, sousClasse, Enum.ItemClass.Weapon, Enum.ItemWeaponSubclass.Fishingpole)
end

-- Ce qu'il y a dans une main : { id, lien }, false si elle est vide, nil si c'est illisible.
local function lireMain(emplacement)
	local id = GetInventoryItemID("player", emplacement)
	if secret(id) then return nil end
	if not id then return false end
	local lien = GetInventoryItemLink("player", emplacement)
	if secret(lien) or type(lien) ~= "string" then lien = nil end
	return { id = id, lien = lien }
end

-- Sur ce client la canne est une arme tenue en main droite.
-- true ou false, puis l'identifiant de la canne ; nil si la main est illisible.
local function canneEnMain()
	local main = lireMain(INVSLOT_MAINHAND)
	if main == nil then return nil end
	if main == false then return false end
	local canne = estCanneID(main.id)
	if canne == nil then return nil end
	return canne, canne and main.id or nil
end

-- Les deux mains et la canne, en une lecture : droite, gauche ({ id, lien }, false ou nil), puis
-- true si la main droite tient une canne, false sinon, nil si c'est illisible.
local function lireMains()
	local droite, gauche = lireMain(INVSLOT_MAINHAND), lireMain(INVSLOT_OFFHAND)
	local canne
	if droite == false then
		canne = false
	elseif droite then
		canne = estCanneID(droite.id)
	end
	return droite, gauche, canne
end

local function nomArme(arme)
	if type(arme) ~= "table" then return nil end
	return R.NomLien(arme.lien, "objet " .. tostring(arme.id))
end

-- "Épée courte et Grand bouclier", ou nil si la mémoire est vide.
local function nomsArmes(memoire)
	if type(memoire) ~= "table" then return nil end
	local noms = {}
	noms[#noms + 1] = nomArme(memoire.droite)
	noms[#noms + 1] = nomArme(memoire.gauche)
	if #noms == 0 then return nil end
	return table.concat(noms, " et ")
end

-- La page Pêche s'y branche pour se réafficher quand l'arme retenue change.
local function prevenir()
	if P.auChangement then P.auChangement() end
end

-- Le contenu des sacs : liste de { sac, case, id, lien, verrou, canne }, et `complet` (false si
-- une lecture a été illisible : on ne peut alors pas affirmer qu'un objet n'y est pas).
local function lireSacs()
	local objets, complet = {}, true
	for sac = BACKPACK_CONTAINER, NUM_BAG_SLOTS do
		local cases = C_Container.GetContainerNumSlots(sac)
		if secret(cases) or type(cases) ~= "number" then
			complet = false
		else
			for case = 1, cases do
				local info = C_Container.GetContainerItemInfo(sac, case)
				if info then
					local id, lien, verrou = info.itemID, info.hyperlink, info.isLocked
					if secret(id) or secret(lien) or secret(verrou) or type(id) ~= "number" then
						complet = false
					else
						local canne = estCanneID(id)
						if canne == nil then complet = false end
						objets[#objets + 1] = { sac = sac, case = case, id = id, lien = lien, verrou = verrou == true, canne = canne == true }
					end
				end
			end
		end
	end
	return objets, complet
end

local function touchesDe(liaison)
	local liste = {}
	local t1, t2 = GetBindingKey(liaison)
	if t1 then liste[#liste + 1] = t1 end
	if t2 then liste[#liste + 1] = t2 end
	return liste
end

local function touches() return touchesDe(LIAISON) end
local function touchesArme() return touchesDe(LIAISON_ARME) end

-- Comment reprendre son arme, pour les messages : la touche liée, ou la marche à suivre.
local function aideReprise()
	local liste = touchesArme()
	if #liste > 0 then return "la touche " .. table.concat(liste, " ou ") .. " reprend votre arme." end
	return "pour reprendre votre arme, liez une touche : Échap, Options, Raccourcis clavier, catégorie « zant », ligne « Pêche : reprendre mon arme »."
end

local function lireEtat()
	local enCombat = true
	if not InCombatLockdown() then enCombat = lireBool(UnitAffectingCombat("player")) end
	local canne, idCanne = canneEnMain()
	return {
		rang = rangConnu(), canne = canne, idCanne = idCanne, combat = enCombat,
		monte = lireBool(IsMounted()), nage = lireBool(IsSwimming()), bouge = lireBool(IsPlayerMoving()),
	}
end

---------------------------------------------------------------------------
-- Mode pêche : réglages du jeu tenus, puis rendus
---------------------------------------------------------------------------
local function tenir(liste)
	for _, entree in ipairs(liste) do
		local ok, raison = ns.TenirCVar(ID, entree[1], entree[2])
		if not ok then ns.Debug("pêche : " .. tostring(raison)) end
	end
end

local function lacher(liste)
	for _, entree in ipairs(liste) do ns.LacherCVar(ID, entree[1]) end
end

local function tenirSon()
	for _, entree in ipairs(R.SON) do
		-- Un réglage de son déjà à la bonne valeur est celui de Virgile : on n'y touche pas
		-- (le tenir le ferait revenir à la valeur par défaut du jeu, pas à la sienne).
		local actuelle = C_CVar.GetCVar(entree[1])
		if actuelle ~= nil and not ns.MemeValeur(actuelle, entree[2]) then
			ns.TenirCVar(ID, entree[1], entree[2])
		end
	end
end

local function sortirMode()
	generationMode = generationMode + 1
	modePeche = false
	lacher(R.CIBLAGE)
	lacher(R.SON)
end

-- Chaque activité repousse la fin du mode. Un vieux minuteur (autre génération) ne fait rien.
local function activite()
	generationMode = generationMode + 1
	local generation = generationMode
	C_Timer.After(R.Delai(P.Reglages().delai), function()
		if generation ~= generationMode or not modePeche then return end
		if canalisation then activite() else sortirMode() end
	end)
end

local function entrerMode()
	if not modePeche then
		modePeche = true
		tenir(R.CIBLAGE)
		if P.Reglages().son then tenirSon() end
	end
	activite()
end

---------------------------------------------------------------------------
-- Canne et arme : le bouton sécurisé est armé d'une macro d'équipement, le temps d'un clic
---------------------------------------------------------------------------
local function armerMacro(self, texte)
	self:SetAttribute("macrotext", texte)
	self:SetAttribute("type", "macro")
end

-- Renvoie true si le bouton est armé pour équiper la canne. Sinon false, puis true si l'on
-- sait qu'il n'y a aucune canne dans les sacs.
local function equiperCanne(self)
	local commande = SLASH_EQUIP1
	if type(commande) ~= "string" then
		ns.Debug("pêche : commande d'équipement absente de ce client")
		return false, false
	end
	local sacs, complet = lireSacs()
	local cannes = {}
	for _, objet in ipairs(sacs) do
		if objet.canne and not objet.verrou then cannes[#cannes + 1] = objet end
	end
	local canne = R.ChoisirCanne(cannes, lirePerso().canne)
	if not canne then return false, complet end
	local memoire = R.ArmesAMemoriser(lireMain(INVSLOT_MAINHAND), lireMain(INVSLOT_OFFHAND))
	if memoire and not R.MemesArmes(perso.armes, memoire) then
		perso.armes = memoire
		prevenir()
	end
	armerMacro(self, R.MacroEquiper(commande, nil, { canne }))
	direRare("equipe", "canne à pêche équipée. Appuyez encore pour lancer ; " .. aideReprise())
	return true
end

-- Touche « reprendre mon arme » (clic droit du bouton) : remet en main ce qui manque de l'arme
-- retenue. Sans effet si tout y est déjà. Chaque décision est notée dans le relevé.
local function reprendreArmes(self)
	if not P.Reglages().equiper then
		direRare("sansoption", "l'option « Canne et arme » est désactivée (page Pêche) : la touche ne reprend rien.")
		noter("reprise : option « Canne et arme » coupée, rien")
		return
	end
	local droite, gauche = lireMain(INVSLOT_MAINHAND), lireMain(INVSLOT_OFFHAND)
	if droite == nil or gauche == nil then
		noter("reprise : mains illisibles, rien")
		return
	end
	local manque = R.ArmesAReprendre(lirePerso().armes, { droite = droite and droite.id or nil, gauche = gauche and gauche.id or nil })
	if not manque then
		direRare("sansarme", "aucune arme retenue. Prenez votre arme en main : elle est retenue toute seule (ou page Pêche, bouton « Retenir »).")
		noter("reprise : aucune arme retenue, rien")
		return
	end
	sortirMode() -- reprendre son arme, c'est avoir fini de pêcher : le son et le ciblage sont rendus
	if #manque == 0 then
		direRare("dejaarme", "votre arme est déjà en main.")
		noter("reprise : arme déjà en main, rien")
		return
	end
	-- /equip : la commande qui équipe la canne (validée en jeu). /equipslot : seulement quand il
	-- faut imposer la main (SlashCommands.lua:428-445) ; son absence n'empêche pas la reprise.
	local commande, commandeEmplacement = SLASH_EQUIP1, SLASH_EQUIP_TO_SLOT1
	if type(commandeEmplacement) ~= "string" then commandeEmplacement = nil end
	if type(commande) ~= "string" then
		direRare("sanscommande", "la commande d'équipement est absente de ce client : reprise impossible.")
		noter("reprise : commande /equip absente, rien")
		return
	end
	-- La main droite ne peut recevoir que l'arme : elle tient la canne (à deux mains) ou rien.
	local droiteLibre = droite == false or estCanneID(droite.id) == true
	local sacs, complet = lireSacs()
	local pris, objets, noms, absents = {}, {}, {}, {}
	for _, arme in ipairs(manque) do
		local nom = R.NomLien(arme.lien, "objet " .. arme.id)
		-- Le lien exact d'abord, sinon le même identifiant d'objet : cela suffit.
		local objet = R.TrouverDansSacs(sacs, arme.id, arme.lien, pris)
		if objet then
			local emplacement
			if R.RepriseParEmplacement(arme.main, droiteLibre, commandeEmplacement ~= nil) then
				emplacement = arme.main == "droite" and INVSLOT_MAINHAND or INVSLOT_OFFHAND
			end
			objets[#objets + 1] = { sac = objet.sac, case = objet.case, emplacement = emplacement }
			noms[#noms + 1] = nom
		else
			local _, pourquoi = R.RaisonAbsence(sacs, arme.id, complet)
			absents[#absents + 1] = nom .. " (" .. pourquoi .. ")"
		end
	end
	if #absents > 0 then
		-- Pas de `direRare` : sans ce message, la touche semble ne rien faire du tout.
		ns.Dire("pêche : arme introuvable dans les sacs : " .. table.concat(absents, ", ") ..
			". Pour en retenir une autre : prenez-la en main, ou page Pêche, bouton « Retenir ».")
	end
	if #objets == 0 then
		noter("reprise : arme introuvable dans les sacs (" .. table.concat(absents, ", ") .. "), rien")
		return
	end
	local macro = R.MacroEquiper(commande, commandeEmplacement, objets)
	armerMacro(self, macro)
	direRare("reprise", "arme reprise : " .. table.concat(noms, ", ") .. ".")
	noter("reprise : bouton armé, macro « " .. R.MacroEnLigne(macro) .. " »")
end

---------------------------------------------------------------------------
-- Arme retenue : suivie en continu, corrigeable à la main
---------------------------------------------------------------------------
local suiviPrevu = false

-- Relit les mains et retient ce qu'elles portent, sauf la canne (règles : R.ArmesASuivre).
-- Lecture seule du jeu, écriture dans nos réglages : permis en combat.
-- En forme (ours, félin…), le jeu peut mettre une arme de forme en main : on ne retient rien
-- tant que le personnage est transformé (constat du test 0.4.0 : « Marteau ursin » retenu à tort).
-- Seulement pour un druide : chez les autres classes ce numéro n'est pas une transformation
-- (postures du guerrier, toujours différentes de 0 ; camouflage, forme d'ombre, auras), et la
-- garde empêcherait à jamais de retenir leur arme. UnitClass : UnitDocumentation.lua:911.
local function transforme()
	if type(GetShapeshiftForm) ~= "function" then return false end
	if type(UnitClass) == "function" then
		local _, classe = UnitClass("player")
		if not secret(classe) and type(classe) == "string" and classe ~= "DRUID" then return false end
	end
	local forme = GetShapeshiftForm()
	if secret(forme) or type(forme) ~= "number" then return true end
	return forme ~= 0
end

local function suivreArmes()
	if not marche or not P.Reglages().equiper then return end
	if transforme() then return end
	local droite, gauche, canne = lireMains()
	local nouvelle = R.ArmesASuivre(lirePerso().armes, droite, gauche, canne)
	if not nouvelle or R.MemesArmes(perso.armes, nouvelle) then return end
	perso.armes = nouvelle
	noter("arme retenue : " .. tostring(nomsArmes(nouvelle)))
	prevenir()
end

-- PLAYER_EQUIPMENT_CHANGED(equipmentSlot, hasCurrent) : PaperDollInfoDocumentation.lua:386-392,
-- écouté de la même façon par Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:2055-2059.
-- Un échange touche souvent les deux mains en deux événements : une seule relecture, un peu après.
ns.Ecouter("PLAYER_EQUIPMENT_CHANGED", function(emplacement)
	if not ns.Actif(ID) or suiviPrevu then return end
	if not secret(emplacement) and emplacement ~= INVSLOT_MAINHAND and emplacement ~= INVSLOT_OFFHAND then return end
	suiviPrevu = true
	C_Timer.After(R.SUIVI_DELAI, function()
		suiviPrevu = false
		suivreArmes()
	end)
end)

-- En quittant une forme, l'arme normale revient en main : on relit (SpellBookDocumentation.lua:992).
ns.Ecouter("UPDATE_SHAPESHIFT_FORM", function()
	if not ns.Actif(ID) or suiviPrevu then return end
	suiviPrevu = true
	C_Timer.After(R.SUIVI_DELAI, function()
		suiviPrevu = false
		suivreArmes()
	end)
end)

-- Bouton « Retenir ce que j'ai en main maintenant » : renvoie true ou false, puis un texte.
-- Ici la règle de « reprise en cours » ne joue pas : c'est Virgile qui décide.
function P.RetenirArmes()
	local droite, gauche, canne = lireMains()
	if droite == nil or gauche == nil or canne == nil then
		return false, "vos mains sont illisibles pour l'instant : réessayez."
	end
	if canne then return false, "vous tenez la canne à pêche : prenez d'abord votre arme en main." end
	local memoire = R.ArmesAMemoriser(droite, gauche)
	if not memoire then return false, "vos mains sont vides : rien à retenir." end
	lirePerso().armes = memoire
	noter("arme retenue à la main : " .. tostring(nomsArmes(memoire)))
	return true, "arme retenue : " .. tostring(nomsArmes(memoire)) .. "."
end

-- Bouton « Oublier ». La prochaine arme prise en main sera retenue à son tour.
function P.OublierArmes()
	lirePerso().armes = nil
	noter("arme oubliée")
end

---------------------------------------------------------------------------
-- Le bouton sécurisé et les liaisons
---------------------------------------------------------------------------
-- Avant chaque clic de la touche (code ordinaire, hors combat) : on arme le bouton seulement
-- si tout est en ordre. Sinon il ne fait rien, avec un message rare.
-- `souris` : "LeftButton" pour la touche de pêche, "RightButton" pour la touche « reprendre mon
-- arme » ; `appui` : true à l'appui, false au relâchement (PreClick reçoit « button, down » :
-- Blizzard_RestrictedAddOnEnvironment/SecureHandlers.lua:272 et 399).
-- Les attributs « type », « spell » et « macrotext » posés sans préfixe ni suffixe valent pour
-- tous les boutons et tous les modificateurs (Blizzard_FrameXML/SecureTemplates.lua:29 et 119-138).
local function avantClic(self, souris, appui)
	local droit = souris == "RightButton"
	if InCombatLockdown() then
		if droit then noter("clic droit reçu en combat : rien") end
		return
	end
	self:SetAttribute("type", nil)
	if not ns.Actif(ID) then return end
	if droit then
		noter("clic droit reçu (" .. (appui and "appui" or "relâchement") .. ")")
		reprendreArmes(self)
		return
	end
	local etat = lireEtat()
	if P.Reglages().equiper and R.DoitEquiper(etat) then
		local arme, aucune = equiperCanne(self)
		if arme then
			noter("appui, touche sur lancer : équiper la canne", true)
			return
		end
		etat.sansCanne = aucune
	end
	local code, texte = R.Empechement(etat)
	if code then
		direRare(code, texte)
		noter("appui, touche sur lancer : refus (" .. code .. ")", true)
		return
	end
	if etat.idCanne then lirePerso().canne = etat.idCanne end
	self:SetAttribute("spell", etat.rang)
	self:SetAttribute("type", "spell")
	entrerMode()
	noter("appui, touche sur lancer : lancer", true)
end

-- Après chaque clic : le bouton est désarmé. Un clic qui arriverait sans passer par `avantClic`
-- (verrouillage de combat) ne rejoue donc jamais un vieux sort ni une vieille macro d'équipement.
local function apresClic(self)
	if InCombatLockdown() then return end
	self:SetAttribute("type", nil)
end

local function creerBouton()
	proprietaire = CreateFrame("Frame")
	bouton = CreateFrame("Button", NOM_BOUTON, UIParent, "SecureActionButtonTemplate")
	bouton:Hide()
	bouton:SetScript("PreClick", avantClic)
	bouton:SetScript("PostClick", apresClic)
end

local function toucheTenue(liste)
	for _, touche in ipairs(liste) do
		local base = R.BaseTouche(touche)
		if base and lireBool(IsKeyDown(base)) == true then return true end
	end
	return false
end

-- La seule fonction qui touche au bouton et aux liaisons. Elle ne suit aucun ordre reçu :
-- elle regarde l'état voulu maintenant et s'y conforme. En combat, elle attend.
-- `force` : reposer même si rien ne semble avoir changé, et sans attendre le relâchement.
local synchroniser
synchroniser = function(force)
	if InCombatLockdown() then
		if not synchroEnAttente then
			synchroEnAttente = true
			ns.QuandPermis(function()
				synchroEnAttente = false
				synchroniser(true)
			end)
		end
		return
	end
	if enSynchro then return end

	local rang = marche and rangConnu() or nil
	local liste = marche and touches() or {}
	local action = R.Liaison({ actif = marche, combat = combat, rang = rang, touches = #liste, canalisation = canalisation })

	-- Le bouton existe dès que le module marche, même sans touche de pêche : la liaison
	-- « reprendre mon arme » du jeu le clique directement.
	if not bouton then
		if not marche then return end
		creerBouton()
		noter("bouton sécurisé créé")
	end

	local clics = R.Clics(C_CVar.GetCVar("ActionButtonUseKeyDown") == "1")
	if clics ~= clicsPoses then
		bouton:RegisterForClicks(clics)
		clicsPoses = clics
	end
	if not action then bouton:SetAttribute("type", nil) end

	-- De « relever » à « lancer » : tant que la touche est tenue, on attend. Sinon son
	-- relâchement cliquerait le bouton et relancerait la ligne (clients réglés « au relâchement »).
	if not force and actionPosee == "relever" and action == "lancer" and attente < R.ATTENTE_MAX and toucheTenue(liste) then
		attente = attente + 1
		C_Timer.After(R.ATTENTE_PAS, function() synchroniser() end)
		return
	end
	attente = 0

	local nouvelle = R.Signature(action, liste)
	if not force and nouvelle == signature then return end

	enSynchro = true -- poser une liaison déclenche UPDATE_BINDINGS : pas de boucle
	ClearOverrideBindings(proprietaire)
	for _, touche in ipairs(liste) do
		if action == "lancer" then
			SetOverrideBindingClick(proprietaire, false, touche, NOM_BOUTON, "LeftButton")
		elseif action == "relever" then
			SetOverrideBinding(proprietaire, true, touche, "INTERACTTARGET")
		end
	end
	if action ~= actionPosee then noter("touche posée sur : " .. tostring(action)) end
	actionPosee = action
	signature = nouvelle
	enSynchro = false
end

---------------------------------------------------------------------------
-- Canalisation : la touche relève, puis revient au lancer
---------------------------------------------------------------------------
-- Mode debug : pendant la canalisation, la touche est sur une action du jeu et aucun code de
-- zant ne voit l'appui. On lit donc la touche à intervalles courts, le temps de la canalisation
-- seulement, pour noter ce que le jeu visait à chaque appui. Un appui plus bref que
-- R.JOURNAL_PAS peut échapper au relevé.
local function lireAppui()
	if R.NouvelAppui(veilleCanal, toucheTenue(touchesCanal)) then
		appuisCanal = appuisCanal + 1
		noter(depuis() .. " appui, touche sur " .. tostring(actionPosee), true)
	end
end

local function veiller(generation)
	if generation ~= generationCanal or not canalisation or not enDebug() then return end
	lireAppui()
	C_Timer.After(R.JOURNAL_PAS, function() veiller(generation) end)
end

ns.Ecouter("UNIT_SPELLCAST_CHANNEL_START", function(unite, _, spellID)
	if not ns.Actif(ID) then return end
	if secret(unite) or unite ~= "player" then return end
	if secret(spellID) or not R.EstPeche(spellID) then return end
	canalisation = true
	generationCanal = generationCanal + 1
	local generation = generationCanal
	debutCanal, appuisCanal = GetTime(), 0
	session.lancers = session.lancers + 1
	lirePerso().lancers = perso.lancers + 1
	entrerMode()
	synchroniser()
	if enDebug() then
		noter("ligne à l'eau ; ciblage doux " .. tostring(C_CVar.GetCVar("SoftTargetInteract")) ..
			", portée " .. tostring(C_CVar.GetCVar("SoftTargetInteractRange")) ..
			", arc " .. tostring(C_CVar.GetCVar("SoftTargetInteractArc")), true)
		veilleCanal, touchesCanal = {}, touches()
		veiller(generation)
	end
	-- Secours : si la fin de la canalisation ne nous parvient jamais, la touche revient au lancer.
	C_Timer.After(R.SECOURS_CANAL, function()
		if generation ~= generationCanal or not canalisation then return end
		ns.Debug("pêche : fin de canalisation non reçue, touche rendue au lancer")
		noter(depuis() .. " secours : fin de canalisation non reçue")
		canalisation = false
		synchroniser(true)
	end)
end)

ns.Ecouter("UNIT_SPELLCAST_CHANNEL_STOP", function(unite)
	-- Pas de test ns.Actif : on nettoie toujours. Toute fin de canalisation du joueur termine la pêche.
	if not canalisation then return end
	if secret(unite) or unite ~= "player" then return end
	if enDebug() then
		lireAppui() -- l'appui qui vient de relever est souvent encore tenu : on ne le manque pas
		noter(depuis() .. " fin de canalisation, " .. R.Pluriel(appuisCanal, "appui") .. " vu" .. (appuisCanal > 1 and "s" or ""), true)
	end
	canalisation = false
	generationCanal = generationCanal + 1
	if modePeche then activite() end
	synchroniser()
end)

-- Relevé : à quel moment le bouchon devient (ou cesse d'être) la cible douce du jeu.
ns.Ecouter("PLAYER_SOFT_INTERACT_CHANGED", function(_, nouvelle)
	if not canalisation or not enDebug() or not ns.Actif(ID) then return end
	noter(depuis() .. " cible douce -> " .. (secret(nouvelle) and "illisible" or R.SorteGUID(nouvelle)))
end)

---------------------------------------------------------------------------
-- Combat : la touche est rendue au jeu, les réglages aussi
---------------------------------------------------------------------------
-- Cet événement arrive juste avant le verrouillage (SBF/Core.lua:1303-1322) : c'est le dernier
-- moment pour rendre la touche. S'il est déjà trop tard, `synchroniser` attend la fin du combat.
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	combat = true
	if canalisation then noter(depuis() .. " combat : pêche interrompue") end
	canalisation = false
	generationCanal = generationCanal + 1
	if not marche then return end
	sortirMode()
	synchroniser(true)
end)

ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	combat = false
	if not marche and not bouton then return end
	synchroniser(true)
end)

---------------------------------------------------------------------------
-- Ce qui change en cours de route : touche choisie, réglage « à l'appui », sorts appris
---------------------------------------------------------------------------
ns.Ecouter("UPDATE_BINDINGS", function()
	if enSynchro or not ns.Actif(ID) then return end
	synchroniser()
end)

ns.Ecouter("CVAR_UPDATE", function(nom)
	if not ns.Actif(ID) or secret(nom) or type(nom) ~= "string" then return end
	if nom:lower() == "actionbuttonusekeydown" then synchroniser() end
end)

ns.Ecouter("SPELLS_CHANGED", function()
	local module = ns.modules[ID]
	if module.etat == "actif" then
		synchroniser()
	elseif module.etat == "indisponible" and ns.ModuleVoulu(ID) and not ZantDB.arret and rangConnu() then
		-- La pêche vient d'être apprise (ou le grimoire n'était pas prêt à la connexion).
		ns.ActiverModule(ID)
	end
end)

---------------------------------------------------------------------------
-- Butin : compter la prise, la ramasser
---------------------------------------------------------------------------
ns.Ecouter("LOOT_READY", function(ramassageDuJeu)
	if not ns.Actif(ID) then return end
	local dePeche = IsFishingLoot()
	if secret(dePeche) or not dePeche then return end
	local nombre = GetNumLootItems()
	if secret(nombre) or type(nombre) ~= "number" or nombre < 1 then return end
	if not butinCompte then
		butinCompte = true
		session.prises = session.prises + 1
		lirePerso().prises = perso.prises + 1
		if modePeche then activite() end
		noter("prise : " .. R.Pluriel(nombre, "objet"))
	end
	if not P.Reglages().ramassage then return end
	-- Le jeu ramasse déjà lui-même (option « butin automatique » ou touche) : on le laisse faire.
	if lireBool(ramassageDuJeu) == true then return end
	-- Ce qui ne peut pas être pris (sacs pleins, objet lié à confirmer) reste dans la fenêtre du jeu.
	for emplacement = nombre, 1, -1 do LootSlot(emplacement) end
end)

ns.Ecouter("LOOT_CLOSED", function() butinCompte = false end)

---------------------------------------------------------------------------
-- Module
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Pêche",
	description = "Une seule touche pour équiper la canne, lancer la ligne et la relever, et une deuxième pour reprendre la dernière arme tenue (toutes deux à choisir dans les raccourcis du jeu, catégorie zant ; l'arme est visible et corrigeable dans la page Pêche). Pendant la pêche : bouchon ciblable de loin, effets sonores montés, musique et ambiance coupées, butin ramassé. Tout est rendu après un délai sans pêcher, en combat et à la désactivation. Reprise de l'arme jamais validée en jeu.",
	defaut = false,
	remplace = { "BetterFishing", "SBF" },
	activer = function()
		P.Reglages()
		lirePerso()
		if not rangConnu() then
			return false, "ce personnage ne connaît pas la pêche (à apprendre chez un maître pêcheur)"
		end
		marche = true
		synchroniser(true)
		suivreArmes() -- l'arme en main à l'activation est déjà « la dernière tenue »
		return true
	end,
	desactiver = function()
		marche = false
		canalisation = false
		generationCanal = generationCanal + 1
		sortirMode()
		synchroniser(true)
	end,
})

---------------------------------------------------------------------------
-- Pour la page, la commande et les essais
---------------------------------------------------------------------------
function P.Etat()
	local module = ns.modules[ID]
	local total = lirePerso()
	local armes = type(total.armes) == "table" and total.armes or {}
	local nom = nomArme
	-- Pour la page : { nom, icone } par main retenue (icone : numéro de fichier, ou nil).
	-- C_Item.GetItemIconByID : ItemDocumentation.lua:611.
	local function fiche(arme)
		if type(arme) ~= "table" then return nil end
		local lire = C_Item.GetItemIconByID
		local icone = lire and lire(arme.id)
		if secret(icone) or type(icone) ~= "number" then icone = nil end
		return { nom = nom(arme), icone = icone }
	end
	return {
		retenue = type(total.armes) == "table",
		ficheDroite = fiche(armes.droite), ficheGauche = fiche(armes.gauche),
		debug = enDebug(),
		module = module.etat, raison = module.raison,
		rang = rangConnu(), canne = canneEnMain() == true, touches = touches(), touchesArme = touchesArme(),
		mode = modePeche, canalisation = canalisation, action = actionPosee,
		lancers = session.lancers, prises = session.prises,
		totalLancers = total.lancers, totalPrises = total.prises,
		arme = nom(armes.droite), armeGauche = nom(armes.gauche),
	}
end

-- option : "son", "ramassage" ou "equiper".
function P.Regler(option, valeur)
	P.Reglages()[option] = valeur and true or false
	if option == "son" and modePeche then
		if reglages.son then tenirSon() else lacher(R.SON) end
	elseif option == "equiper" and marche then
		suivreArmes()
	end
end

function P.ReglerDelai(secondes)
	P.Reglages().delai = R.Delai(secondes)
	if modePeche then activite() end
end

-- /zant peche : l'état en une ligne. /zant peche journal : les dernières lignes du relevé
-- (mode debug). /zant peche journal vide : efface le relevé.
ns.Commande(ID, function(suite)
	local mot, reste = strtrim(suite or ""):lower():match("^(%S*)%s*(.-)$")
	if mot ~= "journal" then
		ns.Dire(R.Resume(P.Etat()))
		return
	end
	local journal = P.Reglages().journal
	if reste == "vide" then
		for i = #journal, 1, -1 do journal[i] = nil end
		ns.Dire("pêche : relevé effacé.")
		return
	end
	if #journal == 0 then
		ns.Dire("pêche : relevé vide. Il se remplit en mode debug (/zant debug), à chaque appui de la touche.")
		return
	end
	for i = math.max(1, #journal - R.JOURNAL_AFFICHE + 1), #journal do ns.Dire(journal[i]) end
	ns.Dire("pêche : " .. R.Pluriel(#journal, "ligne") .. " dans le relevé" .. (enDebug() and "." or " (mode debug coupé : il ne se remplit plus)."))
end, "/zant peche : état de la pêche en une ligne (/zant peche journal : relevé des appuis en mode debug)")
