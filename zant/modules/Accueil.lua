-- zant, données du tableau de bord de l'accueil : les métiers, les résumés d'Attune, de GearQuest
-- et de Forever Goal Tracker, les quêtes à rendre, et la courte liste « À faire maintenant ».
-- Lecture seule : rien n'est écrit, ni dans le jeu, ni chez les autres addons. Aucun événement ici :
-- la page (fenetre/PageAccueil.lua) appelle ces fonctions quand elle s'affiche.
-- Chaque lecteur renvoie nil quand sa source est absente : la page cache alors le bloc.
local _, ns = ...

local S = ns.Style
local D = {}
ns.Accueil = D

D.MAX_METIERS = 6  -- deux principaux et quatre secondaires au plus (le livre du jeu en montre cinq)
D.MAX_RESUME = 2   -- lignes par résumé d'addon
D.MAX_A_FAIRE = 5

-- Une valeur secrète ne se compare pas : on la traite comme absente.
local function clair(valeur)
	if type(issecretvalue) == "function" and issecretvalue(valeur) then return nil end
	return valeur
end

local function charge(addon)
	return S.Appeler("C_AddOns.IsAddOnLoaded", addon) == true
end

-- Appel vers un autre addon : sous pcall, avec un mot en mode debug s'il échoue.
local function chezLautre(qui, fonction, ...)
	local resultats = { pcall(fonction, ...) }
	if not resultats[1] then
		ns.Debug(("accueil : %s a répondu par une erreur (%s)"):format(qui, tostring(resultats[2])))
		return false
	end
	return true, resultats[2], resultats[3]
end

local function paquet(...)
	return select("#", ...), { ... }
end

---------------------------------------------------------------------------
-- Mes métiers
---------------------------------------------------------------------------
-- Sur ce client, GetProfessions rend d'abord les deux métiers principaux, puis les secondaires :
-- « local prof1, prof2, faid, fish, cook = GetProfessions() »
-- (Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:21, fichier chargé pour « camelot » :
-- Blizzard_ProfessionsBook.toc) et « prim1, prim2, sec1 … sec5 »
-- (Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:4). Une compétence d'arme n'y figure
-- jamais : c'est la liste du livre des métiers. Un emplacement vide vaut nil.
-- GetProfessionInfo(indice) : nom, icône, niveau, niveau maximum (même fichier, ligne 55).
-- Renvoie nil si ces fonctions manquent, sinon la liste { nom, icone, rang, maximum, principal }.
function D.Metiers()
	local lister, lire = ns.Resoudre("GetProfessions"), ns.Resoudre("GetProfessionInfo")
	if type(lister) ~= "function" or type(lire) ~= "function" then return nil end
	local nombre, indices = paquet(lister())
	local metiers = {}
	for i = 1, nombre do
		local indice = S.Nombre(indices[i])
		if indice and #metiers < D.MAX_METIERS then
			local nom, icone, rang, maximum = lire(indice)
			nom, rang, maximum, icone = S.Texte(nom), S.Nombre(rang), S.Nombre(maximum), clair(icone)
			if nom and rang then
				if type(icone) ~= "number" and type(icone) ~= "string" then icone = nil end
				metiers[#metiers + 1] = { nom = nom, icone = icone, rang = rang, maximum = maximum or 0, principal = i <= 2 }
			end
		end
	end
	return metiers
end

---------------------------------------------------------------------------
-- Attune : les accès aux donjons et aux raids en cours
---------------------------------------------------------------------------
-- Attune_NextFrameCollect() (Attune/Attune.lua:13339-13481) rend, sans rien écrire, les accès non
-- terminés du personnage avec leur prochaine étape, triés du plus proche de son niveau au plus
-- lointain : { name, attune = { ID, NAME, ICON… }, steps = { … } } ; les entrées « note = true »
-- sont des remarques (« accès dépassés »), pas des accès.
-- L'avancement : Attune_DB.toons[clé].attuned[ID], de 0 à 100 (Attune.lua:1462). La clé du
-- personnage sur Forever : « Prénom Nom », ou le prénom seul (Attune.lua:697-706).
-- Attune_NextStepLabel(étape) : le nom de l'étape dans la langue d'Attune (Attune.lua:13267).
local function avancementAttune()
	local base = ns.Resoudre("Attune_DB")
	local persos = type(base) == "table" and base.toons
	if type(persos) ~= "table" then return nil end
	local prenom, nom = S.Appeler("UnitName", "player")
	prenom, nom = S.Texte(prenom), S.Texte(nom)
	if not prenom then return nil end
	local perso = persos[nom and (prenom .. " " .. nom) or prenom]
	return type(perso) == "table" and type(perso.attuned) == "table" and perso.attuned or nil
end

-- Renvoie nil si Attune n'est pas chargé ; { illisible = true } si sa version n'offre pas la
-- lecture attendue ; sinon { acces = { { nom, icone, part, etape } … }, nombre = }.
function D.Attune()
	if not charge("Attune") then return nil end
	local collecter = ns.Resoudre("Attune_NextFrameCollect")
	if type(collecter) ~= "function" then return { illisible = true } end
	local reussi, liste = chezLautre("Attune", collecter)
	if not reussi or type(liste) ~= "table" then return { illisible = true } end
	local avancement = avancementAttune()
	local nommer = ns.Resoudre("Attune_NextStepLabel")
	local resume = { acces = {}, nombre = 0 }
	for _, entree in ipairs(liste) do
		local fiche = type(entree) == "table" and not entree.note and entree.attune
		if type(fiche) == "table" and type(fiche.NAME) == "string" then
			resume.nombre = resume.nombre + 1
			if #resume.acces < D.MAX_RESUME then
				local pourcent = avancement and tonumber(avancement[fiche.ID])
				local etape
				if type(nommer) == "function" and type(entree.steps) == "table" and entree.steps[1] then
					local lu, texte = chezLautre("Attune", nommer, entree.steps[1])
					if lu and type(texte) == "string" and texte ~= "" then etape = texte end
				end
				resume.acces[#resume.acces + 1] = {
					nom = fiche.NAME, icone = type(fiche.ICON) == "string" and fiche.ICON or nil,
					part = pourcent and pourcent / 100 or nil, etape = etape,
				}
			end
		end
	end
	return resume
end

---------------------------------------------------------------------------
-- GearQuest : les traques suivies
---------------------------------------------------------------------------
-- La table de l'addon est publique : « _G.GearQuest = GQ » (GearQuestForever/Core.lua:11).
-- GearQuest.Tracker:GetTrackedEntries() (Tracker.lua:169-201) : les traques suivies, pas encore
-- obtenues, qui conviennent au personnage, de la plus ancienne à la plus récente ; chaque entrée
-- porte `id` et `itemId`. GearQuest.Data:ShownEntryName(entrée) (Data.lua:564) : le nom de
-- l'objet ; GearQuest.Log:SourceMarkLabel(entrée) (Log.lua:2996) : d'où il vient, en clair.
-- La traque que la flèche de GearQuest guide : GearQuestForeverCharDB.guideEntryId (Guide.lua:32-34).
-- Renvoie nil si GearQuest n'est pas chargé ; { illisible = true } ; sinon
-- { traques = { { nom, icone, source, guidee } … }, nombre = }, la traque guidée en tête.
function D.GearQuest()
	if not charge("GearQuestForever") then return nil end
	local addon = ns.Resoudre("GearQuest")
	local suivi = type(addon) == "table" and addon.Tracker
	if type(suivi) ~= "table" or type(suivi.GetTrackedEntries) ~= "function" then return { illisible = true } end
	local reussi, entrees = chezLautre("GearQuest", suivi.GetTrackedEntries, suivi)
	if not reussi or type(entrees) ~= "table" then return { illisible = true } end

	local perso = ns.Resoudre("GearQuestForeverCharDB")
	local guidee = type(perso) == "table" and perso.guideEntryId or nil
	local ordre = {}
	for _, entree in ipairs(entrees) do
		if type(entree) == "table" then
			if guidee ~= nil and entree.id == guidee then
				table.insert(ordre, 1, entree)
			else
				ordre[#ordre + 1] = entree
			end
		end
	end

	local donnees, journal = addon.Data, addon.Log
	local resume = { traques = {}, nombre = #ordre }
	for i = 1, math.min(#ordre, D.MAX_RESUME) do
		local entree = ordre[i]
		local nom, source
		if type(donnees) == "table" and type(donnees.ShownEntryName) == "function" then
			local lu, texte = chezLautre("GearQuest", donnees.ShownEntryName, donnees, entree)
			if lu and type(texte) == "string" and texte ~= "" then nom = texte end
		end
		if type(journal) == "table" and type(journal.SourceMarkLabel) == "function" then
			local lu, texte = chezLautre("GearQuest", journal.SourceMarkLabel, journal, entree)
			if lu and type(texte) == "string" and texte ~= "" then source = texte end
		end
		local objet = S.Nombre(tonumber(entree.itemId))
		resume.traques[i] = {
			nom = nom or (objet and ("objet n° " .. objet)) or "objet inconnu",
			icone = objet and S.Nombre((S.Appeler("C_Item.GetItemIconByID", objet))) or nil,
			source = source, guidee = guidee ~= nil and entree.id == guidee,
		}
	end
	return resume
end

---------------------------------------------------------------------------
-- Forever Goal Tracker : combien d'objectifs sont suivis
---------------------------------------------------------------------------
-- Cet addon n'offre rien aux autres : sa table est privée et le nom des objectifs n'est pas dans
-- ses données enregistrées. Seul le compte est lisible : ForeverGoalTrackerDB.active[id] = true
-- pour un objectif suivi (ForeverGoalTracker/Core.lua:190-194 et 214), sauf pour un objectif à
-- plusieurs volets, suivi quand un volet au moins est coché dans activeParts[id] (Core.lua:176-178,
-- 192, 224-238). La liste vaut pour tout le compte, pas pour ce seul personnage.
-- Renvoie nil si l'addon n'est pas chargé ; { illisible = true } ; sinon { suivis = }.
function D.Objectifs()
	if not charge("ForeverGoalTracker") then return nil end
	local base = ns.Resoudre("ForeverGoalTrackerDB")
	if type(base) ~= "table" or type(base.active) ~= "table" then return { illisible = true } end
	local volets = type(base.activeParts) == "table" and base.activeParts or {}
	local suivis = 0
	for id, actif in pairs(base.active) do
		if actif == true and type(volets[id]) ~= "table" then suivis = suivis + 1 end
	end
	for _, coches in pairs(volets) do
		if type(coches) == "table" then
			for _, coche in pairs(coches) do
				if coche == true then
					suivis = suivis + 1
					break
				end
			end
		end
	end
	return { suivis = suivis }
end

---------------------------------------------------------------------------
-- Journal de quêtes : les quêtes terminées, à rendre
---------------------------------------------------------------------------
-- C_QuestLog.GetNumQuestLogEntries (QuestLogDocumentation.lua:303, employé par
-- Blizzard_UIPanels_Game/Camelot/QuestMapFrameUtils.lua:16), C_QuestLog.GetInfo (:191 ; champs
-- title, questID, isHeader, isHidden : 1551-1570), C_QuestLog.IsComplete (:734).
-- Les quêtes d'une catégorie repliée dans le journal ne sont pas comptées.
-- Renvoie nil si le journal est illisible, sinon la liste des titres.
function D.QuetesARendre()
	local compter, lire, finie = ns.Resoudre("C_QuestLog.GetNumQuestLogEntries"), ns.Resoudre("C_QuestLog.GetInfo"), ns.Resoudre("C_QuestLog.IsComplete")
	if type(compter) ~= "function" or type(lire) ~= "function" or type(finie) ~= "function" then return nil end
	local lignes = S.Nombre((compter()))
	if not lignes then return nil end
	local titres = {}
	for i = 1, lignes do
		local info = clair(lire(i))
		if type(info) == "table" and clair(info.isHeader) == false and clair(info.isHidden) ~= true then
			local id, titre = S.Nombre(info.questID), S.Texte(info.title)
			if id and titre and clair(finie(id)) == true then titres[#titres + 1] = titre end
		end
	end
	return titres
end

---------------------------------------------------------------------------
-- À faire maintenant : logique pure, aucun appel au jeu
---------------------------------------------------------------------------
D.SEUILS = {
	PIECE_ABIMEE = 0.3,     -- une pièce sous 30 %
	MOYENNE_ABIMEE = 0.5,   -- ou une moyenne sous 50 %
	PLACES_LIBRES = 3,      -- sacs presque pleins : 3 places libres ou moins
	NIVEAU_PROCHE = 0.85,   -- niveau bientôt atteint : 85 % de l'expérience
}

local function pluriel(nombre, un, plusieurs)
	return nombre > 1 and plusieurs or un
end

local function espacer(nombre)
	local C = ns.EconomieCalculs
	return C and C.Nombre(nombre) or tostring(nombre)
end

-- `etat` : ce que la page a lu, chaque champ pouvant manquer :
--   quetes = { titres }, durabilite = { moyenne, pire, piece }, sacs = { libres, total },
--   niveau = { niveau, xp, maximum }, gearquest = (D.GearQuest), attune = (D.Attune), objectifs = (D.Objectifs)
-- Renvoie cinq lignes au plus, de la plus pressante à la moins pressante :
--   { genre, texte, page (identifiant de la page zant qui en dit plus, ou nil), icone (ou nil) }
function D.AFaire(etat)
	local lignes = {}
	local function ajouter(ligne)
		if #lignes < D.MAX_A_FAIRE then lignes[#lignes + 1] = ligne end
	end

	local quetes = etat.quetes
	if quetes and #quetes > 0 then
		local noms = quetes[1]
		if #quetes == 2 then noms = noms .. ", " .. quetes[2] end
		if #quetes > 2 then noms = noms .. ", " .. quetes[2] .. "…" end
		ajouter({ genre = "quete", texte = ("%d quête%s terminée%s à rendre : %s"):format(#quetes, pluriel(#quetes, "", "s"), pluriel(#quetes, "", "s"), noms) })
	end

	local usure = etat.durabilite
	if usure and usure.pire and (usure.pire < D.SEUILS.PIECE_ABIMEE or (usure.moyenne and usure.moyenne < D.SEUILS.MOYENNE_ABIMEE)) then
		local piece = usure.piece or "une pièce"
		if usure.pire <= 0 then
			ajouter({ genre = "reparer", texte = ("Équipement cassé (%s) : passe chez un réparateur"):format(piece) })
		else
			ajouter({ genre = "reparer", texte = ("Équipement abîmé (%s : %d %%) : passe chez un réparateur"):format(piece, math.floor(usure.pire * 100)) })
		end
	end

	local sacs = etat.sacs
	if sacs and sacs.libres and sacs.total and sacs.total > 0 and sacs.libres <= D.SEUILS.PLACES_LIBRES then
		if sacs.libres <= 0 then
			ajouter({ genre = "sacs", texte = "Sacs pleins : vends ou range quelques objets" })
		else
			ajouter({ genre = "sacs", texte = ("Sacs presque pleins : plus que %d place%s libre%s"):format(sacs.libres, pluriel(sacs.libres, "", "s"), pluriel(sacs.libres, "", "s")) })
		end
	end

	local niveau = etat.niveau
	if niveau and niveau.niveau and niveau.xp and niveau.maximum and niveau.maximum > 0 and niveau.xp / niveau.maximum >= D.SEUILS.NIVEAU_PROCHE then
		ajouter({ genre = "niveau", texte = ("Niveau %d bientôt atteint : encore %s XP"):format(niveau.niveau + 1, espacer(math.max(niveau.maximum - niveau.xp, 0))) })
	end

	local traque = etat.gearquest and etat.gearquest.traques and etat.gearquest.traques[1]
	if traque then
		local texte = "Traque d'équipement : " .. traque.nom
		if traque.source then texte = texte .. " (" .. traque.source .. ")" end
		ajouter({ genre = "equipement", texte = texte, page = "equipement", icone = traque.icone })
	end

	local acces = etat.attune and etat.attune.acces and etat.attune.acces[1]
	if acces then
		local texte = "Accès à poursuivre : " .. acces.nom
		if acces.etape then texte = texte .. " — " .. acces.etape end
		ajouter({ genre = "donjons", texte = texte, page = "donjons", icone = acces.icone })
	end

	local suivis = etat.objectifs and etat.objectifs.suivis
	if suivis and suivis > 0 then
		ajouter({ genre = "objectifs", texte = ("%d objectif%s suivi%s dans Goal Tracker"):format(suivis, pluriel(suivis, "", "s"), pluriel(suivis, "", "s")), page = "quetes" })
	end

	if #lignes == 0 then lignes[1] = { genre = "rien", texte = "Rien de pressant : bonne aventure !" } end
	return lignes
end
