-- zant, page « Accueil » : le tableau de bord du personnage, relu à chaque affichage.
-- Un bandeau illustré (zone). À gauche : « À faire maintenant » (cinq lignes au plus), « Mon
-- personnage » (barres d'expérience, de durabilité et de sacs, or avec les pièces du jeu), « Mes
-- métiers », « En bref ». À droite : les résumés d'Attune et de GearQuest (un clic mène à la page
-- zant qui loge l'addon), « Dernièrement » (session et chronique), le modèle 3D du personnage.
-- Les données des métiers et des autres addons viennent de modules/Accueil.lua (ns.Accueil).
-- Lecture seule : rien n'est écrit dans le jeu ni dans les réglages. Pas de module à activer.
local _, ns = ...

local J = ns.ChroniqueJournal
local C = ns.EconomieCalculs
local S = ns.Style

local RECENTES = 6
local HAUTEUR_BANDEAU = 112
local LARGEUR_DROITE = 410
local ECART_COLONNES = 28
local DELAI_DONNEES = 0.5 -- plusieurs événements d'affilée : une seule relecture
-- Emplacements d'équipement : INVSLOT_FIRST_EQUIPPED = 1 et INVSLOT_LAST_EQUIPPED = 19
-- (Blizzard_FrameXMLBase/Constants.lua:136 et 155). Les numéros sont ceux de ce fichier.
local PREMIER_EMPLACEMENT, DERNIER_EMPLACEMENT = 1, 19
local NOMS_EMPLACEMENT = {
	[1] = "tête", [3] = "épaules", [5] = "torse", [6] = "taille", [7] = "jambes", [8] = "pieds",
	[9] = "poignets", [10] = "mains", [15] = "dos", [16] = "main droite", [17] = "main gauche", [18] = "à distance",
}
local VIOLET = { 0.58, 0.1, 0.6 } -- expérience ordinaire ; bleue quand le personnage est reposé

-- Lignes de « Mon personnage » : { libellé, icône, barre ?, détail ? }
local LIGNES = {
	{ "Niveau", "niveau", true, true },
	{ "Or", "economie", false, true },
	{ "Durabilité", "durabilite", true, false },
	{ "Sacs", "sacs", true, false },
}
local BREF = { "mort", "boss", "zone", "session" }

local valeurs = {}  -- [libellé] = texte de la valeur (« Zone » : le grand texte du bandeau)
local barres = {}   -- [libellé] = barre
local details = {}  -- [libellé] = petite ligne sous la valeur
local recentes = {} -- lignes de « Dernièrement »
local iconesRecentes = {}
local bref = {}     -- [type] = texte de « En bref »
local aFaire = {}   -- lignes de « À faire maintenant » : boutons portant icone, texte, page
local metiers = {}  -- cases de « Mes métiers » : { cadre, icone, nom, barre }
local resumes = {}  -- [« attune » ou « gearquest »] = panneau du résumé
local texteSession, texteLieu, bandeau
local blocAFaire, blocMetiers, texteMetiers, blocResumes, blocRecent, colonneDroite

-- Accès pour les essais à blanc.
ns.pageAccueil = {
	valeurs = valeurs, recentes = recentes, barres = barres, details = details, bref = bref, icones = iconesRecentes,
	aFaire = aFaire, metiers = metiers, resumes = resumes,
}

-- Tableau de bord : mesures et couleurs.
local LIGNES_A_FAIRE = 5
local PAS_A_FAIRE = 22
local CASES_METIERS, PAS_METIERS = 6, 26
local HAUTEUR_RESUME, LIGNES_RESUME, ECART_RESUME = 62, 2, 6
local HAUT_RESUMES = 34 -- le titre de la section des résumés
local COULEUR_PRINCIPAL = { 0.85, 0.65, 0.13 }
-- L'icône de chaque genre de ligne de « À faire maintenant » (voir ns.Accueil.AFaire).
local ICONES_A_FAIRE = {
	quete = S.ICONES.quetes, reparer = S.ICONES.durabilite, sacs = S.ICONES.sacs, niveau = S.ICONES.niveau,
	equipement = S.ICONES.equipement, donjons = S.ICONES.donjons, objectifs = S.ICONES.chronique, rien = S.ICONES.accueil,
}
-- Icône du livre des métiers : Blizzard_Professions/Camelot/Blizzard_ProfessionsFrame.lua:114.
local ICONE_METIERS = "Interface\\Icons\\INV_SideTab_Professions_c60"

local nombre, texte = S.Nombre, S.Texte

---------------------------------------------------------------------------
-- « Dernièrement » : les vrais moments du personnage, chacun avec une icône du jeu
---------------------------------------------------------------------------
-- Seules les sortes de cette table sont montrées : niveaux, morts, boss, butin, donjons, lieux,
-- hauts faits, métiers, quêtes notables, notes du joueur. Tout le reste du journal (captures
-- d'écran, premier groupe avec un joueur, sorte ajoutée plus tard) reste dans la page Chronique :
-- depuis que chaque capture est notée, elles chassaient les vrais moments de cette liste.
-- Chaque fichier est cité dans le code Blizzard de ce client ; ce sont les icônes de la page
-- Chronique (S.ICONES de Fenetre.lua pour les six premières sortes, PageChronique.lua pour les autres).
local IMAGES = "Interface\\Icons\\"
local ICONES_MOMENTS = {
	niveau = S.ICONES.niveau,
	mort = S.ICONES.mort,
	boss = S.ICONES.boss,
	butin = S.ICONES.butin,
	entree = S.ICONES.entree,
	sortie = S.ICONES.sortie,
	zone = S.ICONES.zone,
	decouverte = { IMAGES .. "Ability_Tracking" },                          -- Blizzard_ActionBar/Shared/PetActionBar.lua:9
	hautfait = { IMAGES .. "Achievement_General_StayClassy" },              -- Blizzard_Communities/CommunitiesFrame.lua:1439
	metier = { IMAGES .. "INV_MISC_WRENCH_01" },                            -- Blizzard_Console/Blizzard_Console.xml:248
	quete = { "TurnInQuest", IMAGES .. "Achievement_Quests_Completed_06" }, -- MapLegendFrameData.lua:1 ; Blizzard_GlueXML/Mainline/CharacterSelect.lua:1150
	note = { IMAGES .. "INV_Misc_Note_06" },                                -- Blizzard_EventTrace/Blizzard_EventTrace.toc:7
}
-- Repli neutre (la montre de « Dernièrement », Blizzard_TimeManager/Mainline/Blizzard_TimeManager.xml:56) :
-- toujours posé en dernier candidat, pour qu'aucune ligne ne montre le point d'interrogation.
local ICONE_NEUTRE = IMAGES .. "INV_Misc_PocketWatch_01"

-- Les `combien` derniers moments à montrer, du plus récent au plus ancien. Logique pure.
local function momentsRecents(entrees, combien)
	local moments = {}
	for i = #entrees, 1, -1 do
		local entree = entrees[i]
		if type(entree) == "table" and ICONES_MOMENTS[entree.type] then
			moments[#moments + 1] = entree
			if #moments >= combien then break end
		end
	end
	return moments
end

-- L'icône d'un moment : celle de l'objet pour un butin (C_Item.GetItemIconByID :
-- ItemDocumentation.lua:611), puis celles de sa sorte, puis le repli neutre.
local function iconeDuMoment(texture, entree)
	local candidats = {}
	if entree.type == "butin" and nombre(entree.id) then
		candidats[1] = nombre((S.Appeler("C_Item.GetItemIconByID", entree.id)))
	end
	for _, candidat in ipairs(ICONES_MOMENTS[entree.type] or {}) do candidats[#candidats + 1] = candidat end
	candidats[#candidats + 1] = ICONE_NEUTRE
	return S.Icone(texture, candidats)
end

ns.pageAccueil.MomentsRecents, ns.pageAccueil.IconeDuMoment = momentsRecents, iconeDuMoment
ns.pageAccueil.ICONES_MOMENTS, ns.pageAccueil.ICONE_NEUTRE = ICONES_MOMENTS, ICONE_NEUTRE

-- Le niveau, l'expérience et le repos. Renvoie le texte, la part du niveau accomplie (ou nil),
-- le détail (ce qui reste, l'expérience reposée) et si le personnage est reposé.
-- GetXPExhaustion : PlayerScriptDocumentation.lua:1168, employé par Blizzard_StatusTrackingBar/Shared/ExpBar.lua:128.
local function lireNiveau()
	local niveau = nombre(UnitLevel("player"))
	if not niveau then return "inconnu", nil, "", false end
	local xp, maximum = nombre(UnitXP("player")), nombre(UnitXPMax("player"))
	if not xp or not maximum or maximum <= 0 then return tostring(niveau), nil, "", false end
	local resume = ("%d — expérience : %s sur %s (%s %%)"):format(niveau, C.Nombre(xp), C.Nombre(maximum), C.Pourcent(xp / maximum))
	local detail = ("Encore %s XP avant le niveau %d"):format(C.Nombre(math.max(maximum - xp, 0)), niveau + 1)
	local repos = nombre(S.Appeler("GetXPExhaustion"))
	local repose = repos ~= nil and repos > 0
	if repose then detail = detail .. (" — expérience reposée : %s"):format(C.Nombre(repos)) end
	return resume, xp / maximum, detail, repose
end

-- Moyenne des pièces qui ont une durabilité, et la pièce la plus abîmée.
-- Renvoie le texte, la moyenne (de 0 à 1, ou nil), l'état de la pièce la plus abîmée et son nom.
local function lireDurabilite()
	local somme, pieces, pire, emplacementPire = 0, 0, nil, nil
	for emplacement = PREMIER_EMPLACEMENT, DERNIER_EMPLACEMENT do
		local actuelle, maximum = GetInventoryItemDurability(emplacement)
		actuelle, maximum = nombre(actuelle), nombre(maximum)
		if actuelle and maximum and maximum > 0 then
			local part = actuelle / maximum
			somme, pieces = somme + part, pieces + 1
			if not pire or part < pire then pire, emplacementPire = part, emplacement end
		end
	end
	if pieces == 0 then return "aucune pièce d'équipement qui s'use", nil end
	local moyenne = ("moyenne %d %%"):format(math.floor(somme / pieces * 100 + 0.5))
	local nomPire = NOMS_EMPLACEMENT[emplacementPire] or ("emplacement " .. emplacementPire)
	if pire >= 1 then return moyenne .. " — tout est en bon état", somme / pieces, pire, nomPire end
	return ("%s — pièce la plus abîmée : %s, %d %%"):format(moyenne, nomPire, math.floor(pire * 100)), somme / pieces, pire, nomPire
end

-- Les sacs ordinaires seulement ; les sacs spécialisés (famille non nulle) sont comptés à part.
-- Renvoie le texte, les emplacements libres et le total (ou nil si les sacs sont illisibles).
local function lireSacs()
	local premier, dernier = nombre(BACKPACK_CONTAINER), nombre(NUM_BAG_SLOTS)
	if not premier or not dernier then return "inconnu", nil, nil end
	local libres, total, specialises = 0, 0, 0
	for sac = premier, dernier do
		local places = nombre(C_Container.GetContainerNumSlots(sac)) or 0
		local vides, famille = C_Container.GetContainerNumFreeSlots(sac)
		vides, famille = nombre(vides) or 0, nombre(famille) or 0
		if famille == 0 then
			libres, total = libres + vides, total + places
		else
			specialises = specialises + vides
		end
	end
	local resultat = ("%d emplacement%s libre%s sur %d"):format(libres, libres > 1 and "s" or "", libres > 1 and "s" or "", total)
	if specialises > 0 then resultat = resultat .. (" (et %d dans les sacs spécialisés)"):format(specialises) end
	return resultat, libres, total
end

-- La session en cours d'après la chronique : son bilan (ou nil) et tous les bilans.
local function lireSession(donnees)
	local releve
	if ns.Actif("chronique") then
		releve = { t = nombre(GetServerTime()), cuivre = nombre(GetMoney()), niveau = nombre(UnitLevel("player")), xp = nombre(UnitXP("player")) }
	end
	local bilans = C.Bilans(donnees and donnees.sessions, releve)
	local bilan = bilans[#bilans]
	if bilan and not bilan.enCours then bilan = nil end
	return bilan, bilans
end

-- Le mot sur la session en cours : sa durée (le temps de jeu de la session) et l'or.
local function phraseSession(bilan)
	if not ns.Actif("chronique") then
		return "|cffffaa00Le module Chronique est désactivé (page « Réglages et santé ») : rien n'est enregistré en ce moment.|r"
	end
	if not bilan then return "Pas de session en cours dans la chronique." end
	local argent = "or inconnu"
	if bilan.cuivre then
		if bilan.cuivre > 0 then argent = "or gagné : " .. S.Or(bilan.cuivre)
		elseif bilan.cuivre < 0 then argent = "or perdu : " .. S.Or(-bilan.cuivre)
		else argent = "or inchangé" end
	end
	return ("Session en cours : %s, %s."):format(C.Duree(bilan.duree), argent)
end

-- Sous l'or : ce que la session rapporte à l'heure, quand on le sait.
local function detailOr(bilan)
	if not bilan or not bilan.parHeure then return "" end
	return "Cette session : " .. S.Or(bilan.parHeure, true) .. " par heure"
end

---------------------------------------------------------------------------
-- Le modèle 3D du personnage, sous « Dernièrement »
---------------------------------------------------------------------------
-- Une scène de modèles (« ModelScene », le type de cadre de la fiche de personnage de ce client :
-- Blizzard_UIPanels_Game/Camelot/PaperDollFrame.xml:609) avec un seul acteur : le joueur.
-- Pourquoi plus un « PlayerModel » (0.4 à 0.6.0) : sa caméra est réglée par le jeu pour un cadre en
-- hauteur et pour un humanoïde, et rien ne permet d'y lire la taille du modèle. Dans notre cadre
-- large (environ 400 x 250), la tête était coupée, et l'oiseau de la forme de voyage ne montrait
-- que sa moitié basse (test du 23/11/2026). Un acteur de scène, lui, donne sa boîte englobante
-- (GetActiveBoundingBox : FrameAPIModelSceneFrameActorBaseDocumentation.lua:18, lue en six nombres
-- par Blizzard_SharedXML/ModelSceneActorMixin.lua:88) et la scène sait dire où un point de l'espace
-- tombe à l'écran (Project3DPointTo2D : FrameAPIModelSceneFrameDocumentation.lua:333, employée par
-- Blizzard_SharedXML/ModelSceneMixin.lua:321-323). Le cadrage se CALCULE donc : aucune constante
-- par forme, et il suit la taille du cadre.
--
-- Le principe (règles pures plus bas, essayées par essai-pages.lua avec une vraie projection) :
--   * l'acteur est posé à l'origine et tourne sur lui-même ; la caméra reste sur l'axe X, devant
--     lui, et le regarde (un modèle du jeu regarde vers +X : la caméra d'interface des modèles est
--     placée en x = 4 et vise l'origine, Blizzard_SharedXML/Mainline/ModelFrames.lua:70-71) ;
--   * on mesure d'abord ce que le cadre montre : trois points connus sont projetés, ce qui donne
--     l'ouverture réelle de la vue en largeur et en hauteur (V.Etalonner). Si la projection ne
--     répond pas ou donne des valeurs incohérentes, on prend une ouverture prudente tirée du champ
--     de la caméra (V.Champs) : le modèle est alors entier, mais plus petit ;
--   * la distance de la caméra est celle où la boîte du modèle, tournée comme il l'est, tient
--     dans V.REMPLISSAGE du cadre, en hauteur ET en largeur (V.Camera). Elle est recalculée à
--     chaque geste : le modèle reste entier quand on le tourne, même long (félin, ours).
-- Rien de sécurisé. Décor facultatif : si la scène ne peut pas être créée, la page s'en passe.
local DELAI_MODELE = 0.3 -- un changement de tenue arrive en plusieurs événements : une seule relecture

-- Tout ce qui se règle est ici. Les gestes :
--   * tourner (glisser gauche) : 0,01 radian par pixel, comme MODELFRAME_DRAG_ROTATION_CONSTANT
--     (Blizzard_SharedXML/Mainline/ModelFrames.lua:1) ;
--   * zoom (molette) : de 0 (le cadrage : modèle entier) à ZOOM_MAX par pas de ZOOM_PAS, et en
--     arrière jusqu'à ZOOM_RECUL (la caméra s'éloigne) ;
--   * déplacer (glisser droit) : le modèle suit la souris, pixel pour pixel, à tout zoom.
local V = {
	ROTATION_PAR_PIXEL = 0.01,
	ZOOM_MIN = 0, ZOOM_MAX = 0.8, ZOOM_PAS = 0.1,
	ZOOM_RECUL = -1,     -- le plus loin possible à la molette (la caméra est alors deux fois plus loin)
	REMPLISSAGE = 0.86,  -- part du cadre que le modèle entier occupe à l'arrivée (le reste : marge
	                     -- pour ce qui dépasse de la boîte : oreilles, armes, ailes en mouvement)
	RAPPROCHEMENT = 0.9, -- au zoom z, la caméra est à (1 - z x RAPPROCHEMENT) de sa distance de cadrage
	LACET_CAMERA = math.pi, -- la caméra regarde vers -X (voir plus haut). ESTIMATION à vérifier en jeu.
	ANGLE_DE_FACE = 0,   -- à passer à math.pi si le personnage apparaît de dos à l'arrivée
	CHAMP_DEFAUT = 0.8,  -- champ de la caméra (radians) quand le jeu ne le dit pas. ESTIMATION.
	PROFONDEUR_ETALON = 10, -- distance des points projetés pour mesurer le cadre
	TOLERANCE_ETALON = 0.25, -- écart accepté entre la mesure et ce que la taille du cadre laisse attendre
	-- La boîte d'un humain, tant que celle du modèle n'est pas lisible (modèle en cours de
	-- chargement) : MODEL_SCENE_ACTOR_DIMENSIONS_FOR_NORMALIZATION, ModelSceneActorMixin.lua:85.
	BOITE_ATTENTE = { -0.5, -0.56, 0, 0.5, 0.56, 2.12 },
	ESSAIS_CHARGEMENT = 12, DELAI_CHARGEMENT = 0.2, -- relectures tant que la boîte est illisible
	DELAI_CONFIRMATION = 0.6, -- une relecture de plus, une fois le modèle en place
	PAS_SANS_MESURE = 0.01, -- déplacement par pixel quand la taille du cadre est illisible
}

local function borner(valeur, minimum, maximum)
	if valeur < minimum then return minimum end
	if valeur > maximum then return maximum end
	return valeur
end

-- Un nombre ordinaire : ni absent, ni « pas un nombre », ni démesuré.
local function fini(valeur)
	return type(valeur) == "number" and valeur == valeur and valeur > -1e6 and valeur < 1e6
end

function V.Neuve()
	return { angle = 0, zoom = 0, y = 0, z = 0 }
end

function V.Tourner(vue, pixels)
	vue.angle = vue.angle + pixels * V.ROTATION_PAR_PIXEL
end

-- `crans` : crans de molette, positifs pour s'approcher. `plancher` : le zoom le plus bas permis.
function V.Zoomer(vue, crans, plancher)
	-- Arrondi au centième : dix pas de 0,1 ne doivent pas dériver.
	vue.zoom = borner(math.floor((vue.zoom + crans * V.ZOOM_PAS) * 100 + 0.5) / 100, plancher or V.ZOOM_RECUL, V.ZOOM_MAX)
end

function V.Recentrer(vue)
	vue.angle, vue.zoom, vue.y, vue.z = 0, 0, 0, 0
end

function V.EstNeuve(vue)
	return vue.angle == 0 and vue.zoom == 0 and vue.y == 0 and vue.z == 0
end

-- La boîte englobante d'un modèle, mise à l'échelle de l'acteur : { x1, x2, y1, y2, bas, haut,
-- rayon } (X : vers l'avant du modèle, Y : sur le côté, Z : vers le haut). nil si elle est
-- illisible ou vide.
function V.Boite(x1, y1, z1, x2, y2, z2, echelle)
	if echelle == nil then echelle = 1 end
	if not (fini(x1) and fini(y1) and fini(z1) and fini(x2) and fini(y2) and fini(z2) and fini(echelle)) or echelle <= 0 then return nil end
	local boite = {
		x1 = math.min(x1, x2) * echelle, x2 = math.max(x1, x2) * echelle,
		y1 = math.min(y1, y2) * echelle, y2 = math.max(y1, y2) * echelle,
		bas = math.min(z1, z2) * echelle, haut = math.max(z1, z2) * echelle,
	}
	if boite.haut - boite.bas <= 0 or (boite.x2 - boite.x1 <= 0 and boite.y2 - boite.y1 <= 0) then return nil end
	local rayon = 0
	for _, x in ipairs({ boite.x1, boite.x2 }) do
		for _, y in ipairs({ boite.y1, boite.y2 }) do rayon = math.max(rayon, math.sqrt(x * x + y * y)) end
	end
	boite.rayon = rayon
	return boite
end

-- La boîte vue par la caméra quand le modèle a tourné de `angle` : sa demi-largeur à l'écran, le
-- milieu de cette largeur, et jusqu'où elle avance vers la caméra.
function V.Silhouette(boite, angle)
	local c, s = math.cos(angle), math.sin(angle)
	local avant, gauche, droite
	for _, x in ipairs({ boite.x1, boite.x2 }) do
		for _, y in ipairs({ boite.y1, boite.y2 }) do
			local vers, cote = x * c - y * s, x * s + y * c
			avant = math.max(avant or vers, vers)
			gauche = math.min(gauche or cote, cote)
			droite = math.max(droite or cote, cote)
		end
	end
	return (droite - gauche) / 2, (droite + gauche) / 2, avant
end

-- L'ouverture prudente de la vue (tangentes des demi-angles, en largeur et en hauteur) pour un
-- champ de caméra `champ` (radians) dans un cadre largeur x hauteur. On ne sait pas si le champ
-- du jeu se compte sur la hauteur, la largeur ou la diagonale du cadre : en le comptant sur la
-- diagonale (comme le fait le calcul de déplacement de Blizzard,
-- Blizzard_SharedXML/Shared/ModelSceneCameras/OrbitCameraMixin.lua:541-556), les deux ouvertures
-- obtenues sont les plus petites des trois lectures : le modèle ne peut qu'être plus petit que
-- prévu, jamais coupé.
function V.Champs(champ, largeur, hauteur)
	if not fini(champ) or champ < 0.05 or champ > 3 then champ = V.CHAMP_DEFAUT end
	if not fini(largeur) or not fini(hauteur) or largeur <= 0 or hauteur <= 0 then largeur, hauteur = 1, 1 end
	local t = math.tan(champ / 2)
	local diagonale = math.sqrt(largeur * largeur + hauteur * hauteur)
	return t * largeur / diagonale, t * hauteur / diagonale
end

-- L'ouverture réelle, mesurée : la caméra est à `profondeur` de l'origine et la regarde ; `centre`,
-- `cote` et `dessus` sont les projections à l'écran ({ x, y }, en pixels depuis le coin bas gauche
-- du cadre) de l'origine, d'un point à une unité sur le côté et d'un point à une unité au-dessus.
-- `largeurPixels`, `hauteurPixels` : la taille du cadre à l'écran. Renvoie les deux tangentes, ou
-- nil si la mesure ne ressemble pas à ce qu'on attend (alors on garde V.Champs) :
--   * l'origine doit tomber au milieu du cadre ;
--   * le point de côté doit partir à l'horizontale, le point du dessus à la verticale ;
--   * les deux ouvertures doivent être dans le rapport largeur / hauteur du cadre.
function V.Etalonner(centre, cote, dessus, profondeur, largeurPixels, hauteurPixels)
	for _, point in ipairs({ centre or false, cote or false, dessus or false }) do
		if type(point) ~= "table" or not fini(point.x) or not fini(point.y) then return nil end
	end
	if not fini(profondeur) or profondeur <= 0 or not fini(largeurPixels) or not fini(hauteurPixels) then return nil end
	if largeurPixels <= 0 or hauteurPixels <= 0 then return nil end
	local tolerance = V.TOLERANCE_ETALON
	local demiL, demiH = largeurPixels / 2, hauteurPixels / 2
	if math.abs(centre.x - demiL) > tolerance * demiL or math.abs(centre.y - demiH) > tolerance * demiH then return nil end
	local dx, dy = math.abs(cote.x - centre.x), math.abs(dessus.y - centre.y)
	if dx < 1e-3 or dy < 1e-3 then return nil end
	if math.abs(cote.y - centre.y) > 0.1 * dx or math.abs(dessus.x - centre.x) > 0.1 * dy then return nil end
	local tanH, tanV = demiL / (dx * profondeur), demiH / (dy * profondeur)
	if tanH < 0.02 or tanH > 5 or tanV < 0.02 or tanV > 5 then return nil end
	local rapport = (tanH / tanV) / (largeurPixels / hauteurPixels)
	if rapport < 1 - tolerance or rapport > 1 + tolerance then return nil end
	return tanH, tanV
end

-- Où mettre la caméra pour cette vue : sa distance à l'axe du modèle, et le point visé (côté,
-- hauteur) avant tout déplacement à la souris. Au zoom 0, la boîte tournée tient dans
-- V.REMPLISSAGE du cadre : sa face la plus proche de la caméra sert de mesure, ce qui est prudent
-- (le reste du modèle est plus loin, donc plus petit à l'écran).
function V.Camera(vue, boite, tanH, tanV)
	local demiLargeur, milieu, avant = V.Silhouette(boite, vue.angle + V.ANGLE_DE_FACE)
	local demiHauteur = (boite.haut - boite.bas) / 2
	local recul = math.max(demiHauteur / tanV, demiLargeur / tanH) / V.REMPLISSAGE
	local facteur = vue.zoom >= 0 and (1 - vue.zoom * V.RAPPROCHEMENT) or (1 - vue.zoom)
	return avant + recul * facteur, milieu, (boite.bas + boite.haut) / 2
end

-- Ce qu'un pixel d'écran vaut dans l'espace du modèle, à la distance du point visé.
function V.ParPixel(distance, tanV, hauteurPixels)
	if not fini(hauteurPixels) or hauteurPixels <= 0 then return V.PAS_SANS_MESURE end
	return distance * tanV / (hauteurPixels / 2)
end

-- dx, dy : déplacement du curseur en pixels (vers la droite, vers le haut). Le modèle suit le
-- curseur ; au plus loin, son bord arrive au milieu du cadre.
function V.Deplacer(vue, dx, dy, parPixel, boite)
	local demiHauteur = (boite.haut - boite.bas) / 2
	vue.y = borner(vue.y + dx * parPixel, -boite.rayon, boite.rayon)
	vue.z = borner(vue.z + dy * parPixel, -demiHauteur, demiHauteur)
end

ns.pageAccueil.vueRegles = V

local scene, acteur     -- la scène et son acteur, ou nil s'ils n'ont pas pu être créés
local vue = V.Neuve()   -- vue choisie à la souris, gardée d'un affichage à l'autre (pas d'une session à l'autre)
local boite             -- la boîte du modèle affiché ; nil tant qu'elle n'a pas été lue
local boiteAttente = V.Boite(V.BOITE_ATTENTE[1], V.BOITE_ATTENTE[2], V.BOITE_ATTENTE[3], V.BOITE_ATTENTE[4], V.BOITE_ATTENTE[5], V.BOITE_ATTENTE[6])
local tanH, tanV = V.Champs(V.CHAMP_DEFAUT, 1, 1) -- l'ouverture de la vue, mesurée ou prudente
local hauteurPixels     -- la hauteur du cadre à l'écran, ou nil si elle est illisible
local etalonne = false  -- l'ouverture vient d'une mesure (et non du champ supposé)
local peutTourner, peutDeplacer, peutProjeter = false, false, false
local apparenceMontree      -- le modèle affiché : un numéro d'apparence (forme), false (le joueur), nil (rien encore)
local generation = 0        -- change à chaque modèle montré : les relectures d'avant s'arrêtent
local modeleARevoir = false -- un rafraîchissement attend la fin du combat
local modelePrevu = false
local prudenceDite = false

local function accueilVisible()
	local page, fenetre = ns.PageCourante(), ns.Fenetre()
	return page ~= nil and page.id == "accueil" and fenetre ~= nil and fenetre:IsShown() == true
end

-- Un oui ou un non du jeu ; nil s'il est absent ou secret (on ne compare jamais une valeur secrète).
local function booleen(valeur)
	if type(issecretvalue) == "function" and issecretvalue(valeur) then return nil end
	if type(valeur) ~= "boolean" then return nil end
	return valeur
end

-- L'apparence à montrer quand le personnage a pris une forme qui remplace son modèle (ours, félin,
-- forme de voyage, aquatique, de vol, loup fantôme...) : son numéro, sinon nil (le joueur lui-même).
-- Mêmes conditions que la fiche de personnage du jeu (Blizzard_SharedXMLBase/ModelSceneUtil.lua:23-41) :
-- une forme est active, l'apparence n'est pas celle d'origine, pas d'image miroir, race d'origine,
-- pas en vol sur un trajet. GetShapeshiftForm : Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:683
-- (0 = aucune forme) ; C_PlayerInfo.GetDisplayID, GetNativeDisplayID, IsDisplayRaceNative, IsMirrorImage :
-- PlayerInfoDocumentation.lua:94, 131, 224, 248 ; UnitOnTaxi : UnitDocumentation.lua:2570.
local function apparenceDeForme()
	local forme = nombre((S.Appeler("GetShapeshiftForm")))
	if not forme or forme <= 0 then return nil end
	local id, origine = nombre((S.Appeler("C_PlayerInfo.GetDisplayID"))), nombre((S.Appeler("C_PlayerInfo.GetNativeDisplayID")))
	if not id or id == 0 or not origine or id == origine then return nil end
	if booleen((S.Appeler("C_PlayerInfo.IsMirrorImage"))) == true then return nil end
	if booleen((S.Appeler("C_PlayerInfo.IsDisplayRaceNative"))) == false then return nil end
	if booleen((S.Appeler("UnitOnTaxi", "player"))) == true then return nil end
	return id
end

-- Trois nombres rendus par la scène, ou les trois de repli.
local function vecteur(methode, x, y, z)
	if type(methode) ~= "function" then return x, y, z end
	local a, b, c = methode(scene)
	a, b, c = nombre(a), nombre(b), nombre(c)
	if not (fini(a) and fini(b) and fini(c)) then return x, y, z end
	return a, b, c
end

-- Applique la vue à la scène : l'acteur tourne, la caméra se place. Rien de protégé : permis en
-- combat (le modèle affiché ne change pas). SetYaw : FrameAPIModelSceneFrameActorBaseDocumentation.lua:600 ;
-- SetCameraOrientationByYawPitchRoll et SetCameraPosition : FrameAPIModelSceneFrameDocumentation.lua:412
-- et 424, employées dans cet ordre de calcul par OrbitCameraMixin.lua:563-564 (la caméra est à
-- « point visé moins distance fois la direction du regard », lignes 574-577 ; la direction pour un
-- lacet de pi est -X, Blizzard_SharedXML/Vector3D.lua:68-72).
local function appliquerVue()
	if not scene then return end
	if peutTourner then acteur:SetYaw(vue.angle + V.ANGLE_DE_FACE) end
	local distance, cote, hauteur = V.Camera(vue, boite or boiteAttente, tanH, tanV)
	scene:SetCameraOrientationByYawPitchRoll(V.LACET_CAMERA, 0, 0)
	local x = 0
	if peutDeplacer and (vue.y ~= 0 or vue.z ~= 0) then
		-- Le modèle va à droite quand la caméra va à gauche : on recule le point visé le long des
		-- axes « droite » et « haut » de la caméra (GetCameraRight, GetCameraUp :
		-- FrameAPIModelSceneFrameDocumentation.lua:122 et 137 ; même emploi, OrbitCameraMixin.lua:410-418).
		local dx, dy, dz = vecteur(scene.GetCameraRight, 0, 1, 0)
		local hx, hy, hz = vecteur(scene.GetCameraUp, 0, 0, 1)
		x = x - dx * vue.y - hx * vue.z
		cote = cote - dy * vue.y - hy * vue.z
		hauteur = hauteur - dz * vue.y - hz * vue.z
	end
	scene:SetCameraPosition(x + distance, cote, hauteur)
	if ns.pageAccueil.recentrer then ns.pageAccueil.recentrer:SetEnabled(not V.EstNeuve(vue)) end
end

-- Où un point de l'espace tombe dans le cadre : { x, y } en pixels d'écran depuis son coin bas
-- gauche (c'est ainsi que Blizzard s'en sert : ModelSceneMixin.lua:530-532), ou nil.
local function projeter(x, y, z)
	local px, py = scene:Project3DPointTo2D(x, y, z)
	px, py = nombre(px), nombre(py)
	if not fini(px) or not fini(py) then return nil end
	return { x = px, y = py }
end

-- Mesure ce que le cadre montre, à sa taille du moment : l'ouverture de la vue (tanH, tanV) et sa
-- hauteur à l'écran. GetCameraFieldOfView : FrameAPIModelSceneFrameDocumentation.lua:65 (radians).
-- La caméra est déplacée pour la mesure : appliquerVue la remet toujours en place ensuite.
local function mesurerCadre()
	local largeur, hauteur, echelle = nombre(scene:GetWidth()), nombre(scene:GetHeight()), nombre(scene:GetEffectiveScale())
	local lisible = fini(largeur) and fini(hauteur) and fini(echelle) and largeur > 0 and hauteur > 0 and echelle > 0
	tanH, tanV = V.Champs(nombre((scene:GetCameraFieldOfView())), lisible and largeur or 1, lisible and hauteur or 1)
	hauteurPixels, etalonne = lisible and hauteur * echelle or nil, false
	if lisible and peutProjeter then
		scene:SetCameraOrientationByYawPitchRoll(V.LACET_CAMERA, 0, 0)
		scene:SetCameraPosition(V.PROFONDEUR_ETALON, 0, 0)
		local mesureH, mesureV = V.Etalonner(projeter(0, 0, 0), projeter(0, 1, 0), projeter(0, 0, 1),
			V.PROFONDEUR_ETALON, largeur * echelle, hauteur * echelle)
		if mesureH then tanH, tanV, etalonne = mesureH, mesureV, true end
	end
	if not etalonne and not prudenceDite then
		prudenceDite = true
		ns.Debug("Accueil, modèle 3D : la mesure du cadre n'a pas répondu, cadrage prudent (modèle entier, plus petit).")
	end
end

-- La boîte du modèle affiché, ou nil tant que le jeu ne la donne pas. Blizzard la lit en six
-- nombres (ModelSceneActorMixin.lua:88 : « peut être nil pour un modèle invisible ») ; la
-- documentation annonce deux vecteurs : les deux lectures sont acceptées.
-- GetScale : FrameAPIModelSceneFrameActorBaseDocumentation.lua:205.
local function lireBoite()
	local a, b, c, d, e, f = acteur:GetActiveBoundingBox()
	if type(a) == "table" and type(b) == "table" and type(a.GetXYZ) == "function" and type(b.GetXYZ) == "function" then
		local x1, y1, z1 = a:GetXYZ()
		d, e, f = b:GetXYZ()
		a, b, c = x1, y1, z1
	end
	local echelle = nombre((acteur:GetScale()))
	if not fini(echelle) or echelle <= 0 then echelle = 1 end
	return V.Boite(nombre(a), nombre(b), nombre(c), nombre(d), nombre(e), nombre(f), echelle)
end

-- Cadre le modèle : mesure le cadre, relit la boîte, pose la vue. Renvoie true si la boîte a été lue.
local function cadrer()
	if not scene then return false end
	mesurerCadre()
	local lue = lireBoite()
	if lue then boite = lue end
	appliquerVue()
	return lue ~= nil
end

-- Le jeu peut finir de charger le modèle après qu'on l'a demandé : on relit la boîte un peu plus
-- tard tant qu'elle est illisible, puis une dernière fois quand elle l'est (elle peut encore
-- changer quand l'équipement arrive). `lue` : la boîte a déjà été lue une fois.
local function suivreChargement(numero, restants, lue)
	if restants <= 0 then return end
	C_Timer.After(lue and V.DELAI_CONFIRMATION or V.DELAI_CHARGEMENT, function()
		if numero ~= generation or not scene or not accueilVisible() then return end
		local maintenant = cadrer()
		if lue then return end
		if maintenant then
			suivreChargement(numero, 1, true)
		else
			suivreChargement(numero, restants - 1, false)
		end
	end)
end

-- Montre le joueur tel qu'il est maintenant. Jamais en combat : SetModelByUnit exige une unité dont
-- l'identité est lisible (RequiresDeclassifiedUnitIdentity) ; on attend la fin du combat.
-- Comme la fiche de personnage du jeu (ModelSceneUtil.lua:14 et 41) : SetModelByCreatureDisplayID
-- pour une forme (FrameAPIModelSceneFrameActorBaseDocumentation.lua:399), sinon SetModelByUnit
-- (ligne 447). Show : ligne 610, appelée ainsi par ModelSceneMixin.lua:410.
local function rafraichirModele()
	if not scene then return end
	if InCombatLockdown() then
		modeleARevoir = true
		return
	end
	modeleARevoir = false
	-- L'apparence a changé depuis le dernier affichage (forme prise ou quittée) : la vue choisie à
	-- la souris et la boîte valaient pour l'autre modèle, on repart du cadrage de celui-ci.
	local apparence = apparenceDeForme() or false
	if apparenceMontree ~= nil and apparence ~= apparenceMontree then
		V.Recentrer(vue)
		boite = nil
	end
	apparenceMontree = apparence
	local pose = false
	if apparence and type(acteur.SetModelByCreatureDisplayID) == "function" then
		pose = booleen((acteur:SetModelByCreatureDisplayID(apparence, true))) == true
	end
	if not pose then acteur:SetModelByUnit("player") end
	acteur:Show()
	generation = generation + 1
	suivreChargement(generation, V.ESSAIS_CHARGEMENT, cadrer())
end

-- Demande un rafraîchissement, un peu plus tard, si la page est toujours regardée.
local function prevoirModele()
	if not scene or modelePrevu or not accueilVisible() then return end
	modelePrevu = true
	C_Timer.After(DELAI_MODELE, function()
		modelePrevu = false
		if accueilVisible() then rafraichirModele() end
	end)
end

-- Glisser à la souris : gauche pour tourner, droit pour déplacer. Le temps du glisser seulement
-- (pas de OnUpdate permanent). GetCursorPosition : Blizzard_SharedXML/Mainline/ModelFrames.lua:31 ;
-- même partage des boutons que Blizzard_Collections/Shared/Blizzard_Wardrobe_Sets.lua:810-829.
-- Renvoie ce qui est branché : tourner, déplacer.
local function brancherGlisser(cadre)
	if type(GetCursorPosition) ~= "function" then return false, false end
	if not peutTourner and not peutDeplacer then return false, false end
	local geste, departX, departY -- geste : "tourner", "deplacer" ou nil
	local function suivre()
		local x, y = GetCursorPosition()
		x, y = S.Nombre(x), S.Nombre(y)
		if not geste or not x or not y then return end
		if geste == "tourner" then
			V.Tourner(vue, x - departX)
		else
			local forme = boite or boiteAttente
			local distance = V.Camera(vue, forme, tanH, tanV)
			V.Deplacer(vue, x - departX, y - departY, V.ParPixel(distance, tanV, hauteurPixels), forme)
		end
		departX, departY = x, y
		appliquerVue()
	end
	local function lacher(self)
		geste = nil
		self:SetScript("OnUpdate", nil)
	end
	cadre:EnableMouse(true)
	cadre:SetScript("OnMouseDown", function(self, bouton)
		local voulu
		if bouton == "LeftButton" and peutTourner then
			voulu = "tourner"
		elseif bouton == "RightButton" and peutDeplacer then
			voulu = "deplacer"
		end
		if not voulu then return end
		local x, y = GetCursorPosition()
		x, y = S.Nombre(x), S.Nombre(y)
		if not x or not y then return end
		geste, departX, departY = voulu, x, y
		self:SetScript("OnUpdate", suivre)
	end)
	cadre:SetScript("OnMouseUp", lacher)
	cadre:SetScript("OnHide", lacher)
	return peutTourner, peutDeplacer
end

-- Molette : zoom borné. EnableMouseWheel : SimpleScriptRegionAPIDocumentation.lua:95 (protégée
-- pour les cadres protégés seulement ; celui-ci ne l'est pas, et elle est appelée à la création).
local function brancherMolette(cadre)
	if type(cadre.EnableMouseWheel) ~= "function" then return false end
	cadre:EnableMouseWheel(true)
	cadre:SetScript("OnMouseWheel", function(_, crans)
		crans = S.Nombre(crans)
		if not crans then return end
		V.Zoomer(vue, crans, V.ZOOM_RECUL)
		appliquerVue()
	end)
	return true
end

-- `dessus` : le bloc sous lequel le modèle commence ; il descend jusqu'au bas de la colonne, et
-- grandit donc tout seul quand un bloc au-dessus disparaît (le cadrage suit : OnSizeChanged).
local function creerModele(droite, dessus)
	-- Un type de cadre ou un modèle d'acteur inconnu lève une erreur : elle est remise à BugSack
	-- (jamais cachée) et la page continue sans modèle. « ModelSceneActorTemplate » : le modèle
	-- d'acteur de toutes les scènes du jeu (Blizzard_SharedXML/ModelSceneActorMixin.xml:3, chargé
	-- sur ce client : Blizzard_SharedXML.toc:158-159), créé ainsi par Blizzard_SharedXMLBase/Pools.lua:570
	-- (CreateActor : FrameAPIModelSceneFrameDocumentation.lua:18).
	local cree, cadre, role = xpcall(function()
		local nouvelle = CreateFrame("ModelScene", nil, droite)
		if type(nouvelle) ~= "table" or type(nouvelle.CreateActor) ~= "function" then return nouvelle, nil end
		return nouvelle, nouvelle:CreateActor(nil, "ModelSceneActorTemplate")
	end, CallErrorHandler)
	if not cree or type(cadre) ~= "table" or type(role) ~= "table" then return end
	for _, methode in ipairs({ "SetCameraPosition", "SetCameraOrientationByYawPitchRoll", "GetCameraFieldOfView" }) do
		if type(cadre[methode]) ~= "function" then return end
	end
	for _, methode in ipairs({ "SetModelByUnit", "GetActiveBoundingBox", "GetScale", "Show" }) do
		if type(role[methode]) ~= "function" then return end
	end
	cadre:SetPoint("TOPLEFT", dessus, "BOTTOMLEFT", 4, -8)
	cadre:SetPoint("BOTTOMRIGHT", droite, "BOTTOMRIGHT", -4, 4)
	S.Panneau(cadre, 0.3)

	peutTourner = type(role.SetYaw) == "function"
	peutDeplacer = type(cadre.GetCameraRight) == "function" and type(cadre.GetCameraUp) == "function"
	peutProjeter = type(cadre.Project3DPointTo2D) == "function"
	scene, acteur = cadre, role
	ns.pageAccueil.modele, ns.pageAccueil.acteur = cadre, role
	-- Pour les essais : la boîte lue, l'ouverture de la vue, et si elle a été mesurée.
	ns.pageAccueil.Cadrage = function() return boite, tanH, tanV, etalonne end
	-- L'acteur à l'origine (SetPosition : FrameAPIModelSceneFrameActorBaseDocumentation.lua:524).
	if type(role.SetPosition) == "function" then role:SetPosition(0, 0, 0) end

	-- Le modèle d'acteur du jeu prévient quand le modèle est chargé et quand sa taille est connue
	-- (ModelSceneActorMixin.lua:47 et 55, appelés lignes 120-137) : le cadrage est refait à ce moment-là.
	local function charge()
		if accueilVisible() then cadrer() end
	end
	if type(role.SetOnModelLoadedCallback) == "function" then role:SetOnModelLoadedCallback(charge) end
	if type(role.SetOnSizeChangedCallback) == "function" then role:SetOnSizeChangedCallback(charge) end
	-- Le cadre change de taille (un résumé apparaît ou disparaît au-dessus) : même chose.
	cadre:SetScript("OnSizeChanged", charge)

	local tourne, deplace = brancherGlisser(cadre)
	local zoome = brancherMolette(cadre)
	local gestes = {}
	if tourne then gestes[#gestes + 1] = "glisser : tourner" end
	if deplace then gestes[#gestes + 1] = "clic droit : déplacer" end
	if zoome then gestes[#gestes + 1] = "molette : zoom" end
	if #gestes == 0 then return end

	local aide = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("BOTTOM", cadre, "BOTTOM", 0, 6)
	local texteAide = table.concat(gestes, " — ")
	aide:SetText(texteAide:sub(1, 1):upper() .. texteAide:sub(2))
	ns.pageAccueil.aideModele = aide

	-- « Recentrer » : revient au cadrage (modèle entier, de face, au milieu), quelle que soit la
	-- forme. Grisé tant que rien n'a bougé. Bouton ordinaire (rien de sécurisé).
	local recentrer = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	recentrer:SetSize(90, 20)
	recentrer:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -6, -6)
	recentrer:SetText("Recentrer")
	recentrer:SetScript("OnClick", function()
		V.Recentrer(vue)
		appliquerVue()
	end)
	ns.pageAccueil.recentrer = recentrer
	recentrer:SetEnabled(false)
end

-- PLAYER_EQUIPMENT_CHANGED : PaperDollInfoDocumentation.lua:386. UNIT_MODEL_CHANGED (changement de
-- forme, de monture) : UnitDocumentation.lua:4420, écouté ainsi par Camelot/PaperDollFrame.lua:412.
ns.Ecouter("PLAYER_EQUIPMENT_CHANGED", prevoirModele)
ns.Ecouter("UNIT_MODEL_CHANGED", function(unite)
	if type(issecretvalue) == "function" and issecretvalue(unite) then return end
	if unite == "player" then prevoirModele() end
end)
ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	if modeleARevoir and accueilVisible() then rafraichirModele() end
end)

-- Le bandeau : la zone en grand, la sous-zone et le repos à droite.
-- IsResting : PlayerScriptDocumentation.lua:1471.
local function rafraichirBandeau()
	valeurs["Zone"]:SetText(texte(GetZoneText()) or "inconnue")
	local morceaux = {}
	morceaux[#morceaux + 1] = texte(S.Appeler("GetSubZoneText"))
	if S.Appeler("IsResting") == true then morceaux[#morceaux + 1] = "au repos" end
	texteLieu:SetText(table.concat(morceaux, " — "))
end

---------------------------------------------------------------------------
-- Tableau de bord : à faire, métiers, résumés des autres addons
---------------------------------------------------------------------------
-- Mène à une page de zant, comme un clic sur son entrée de la barre latérale.
local function allerA(id)
	for _, page in ipairs(ns.pages) do
		if page.id == id and page.bouton then
			local clic = page.bouton:GetScript("OnClick")
			if clic then clic(page.bouton) end
			return
		end
	end
end

local function pageExiste(id)
	for _, page in ipairs(ns.pages) do
		if page.id == id then return true end
	end
	return false
end

-- Les lignes de « À faire maintenant ». `lignes` : le résultat de ns.Accueil.AFaire.
local function rafraichirAFaire(lignes)
	for i, bouton in ipairs(aFaire) do
		local ligne = lignes[i]
		if ligne then
			local candidats = { ligne.icone }
			for _, candidat in ipairs(ICONES_A_FAIRE[ligne.genre] or {}) do candidats[#candidats + 1] = candidat end
			S.Icone(bouton.icone, candidats)
			bouton.texte:SetText(ligne.texte)
			bouton.page = ligne.page and pageExiste(ligne.page) and ligne.page or false
			bouton:EnableMouse(bouton.page ~= false)
			bouton:Show()
		else
			bouton.page = false
			bouton:Hide()
		end
	end
end

-- Les cases de « Mes métiers ». `liste` : le résultat de ns.Accueil.Metiers (nil : bloc caché).
local function rafraichirMetiers(liste)
	if not liste then
		blocMetiers:Hide()
		return
	end
	blocMetiers:Show()
	for i, case in ipairs(metiers) do
		local metier = liste[i]
		if metier then
			S.Icone(case.icone, metier.icone)
			case.nom:SetText(metier.nom)
			if metier.principal then
				case.nom:SetTextColor(S.OR[1], S.OR[2], S.OR[3])
			else
				case.nom:SetTextColor(1, 1, 1)
			end
			if metier.maximum > 0 then
				S.ReglerBarre(case.barre, metier.rang / metier.maximum, ("%d / %d"):format(metier.rang, metier.maximum),
					metier.principal and COULEUR_PRINCIPAL or S.BLEU)
			else
				S.ReglerBarre(case.barre, nil, tostring(metier.rang), S.GRIS)
			end
			case.cadre:Show()
		else
			case.cadre:Hide()
		end
	end
	texteMetiers:SetText(#liste == 0 and "Aucun métier appris pour l'instant." or "")
end

-- Remplit un panneau de résumé. `lignes` : { nom, icone, part (barre) ou detail (texte) } ;
-- `compte` : le petit mot à droite du titre ; `vide` : la phrase quand il n'y a aucune ligne.
local function remplirResume(panneau, lignes, compte, vide)
	panneau.compte:SetText(compte or "")
	panneau.vide:SetText(#lignes == 0 and vide or "")
	for i, rangee in ipairs(panneau.lignes) do
		local ligne = lignes[i]
		if ligne then
			S.Icone(rangee.icone, ligne.icone)
			rangee.icone:Show()
			rangee.nom:SetText(ligne.nom)
			if ligne.part then
				S.ReglerBarre(rangee.barre, ligne.part, math.floor(ligne.part * 100 + 0.5) .. " %", S.CouleurEtat(ligne.part, 0.67, 0.34))
				rangee.barre:Show()
				rangee.detail:SetText("")
			else
				rangee.barre:Hide()
				rangee.detail:SetText(ligne.detail or "")
			end
		else
			rangee.icone:Hide()
			rangee.nom:SetText("")
			rangee.detail:SetText("")
			rangee.barre:Hide()
		end
	end
end

-- Les résumés d'Attune et de GearQuest, l'un sous l'autre. Un addon absent : son panneau disparaît
-- et le reste de la colonne remonte (le modèle 3D, tout en bas, gagne la place).
local function rafraichirResumes(attune, gearquest)
	local y = -HAUT_RESUMES
	local function poser(panneau, present)
		if not present then
			panneau:Hide()
			return false
		end
		panneau:ClearAllPoints()
		panneau:SetPoint("TOPLEFT", blocResumes, "TOPLEFT", 4, y)
		panneau:SetPoint("TOPRIGHT", blocResumes, "TOPRIGHT", -4, y)
		panneau:Show()
		y = y - HAUTEUR_RESUME - ECART_RESUME
		return true
	end

	if poser(resumes.attune, attune ~= nil) then
		if attune.illisible then
			remplirResume(resumes.attune, {}, "", "Résumé indisponible avec cette version d'Attune.")
		else
			remplirResume(resumes.attune, attune.acces, attune.nombre > 0 and (attune.nombre .. " en cours") or "",
				"Aucun accès en cours pour ce personnage.")
		end
	end
	if poser(resumes.gearquest, gearquest ~= nil) then
		if gearquest.illisible then
			remplirResume(resumes.gearquest, {}, "", "Résumé indisponible avec cette version de GearQuest.")
		else
			local lignes = {}
			for i, traque in ipairs(gearquest.traques) do
				lignes[i] = { nom = traque.nom, icone = traque.icone, detail = traque.source }
			end
			local nombreSuivies = gearquest.nombre
			remplirResume(resumes.gearquest, lignes,
				nombreSuivies > 0 and ("%d suivie%s"):format(nombreSuivies, nombreSuivies > 1 and "s" or "") or "",
				"Aucune traque suivie : choisis-en une dans GearQuest.")
		end
	end

	local visible = attune ~= nil or gearquest ~= nil
	blocResumes.visible = visible
	if visible then
		blocResumes:SetHeight(-y)
		blocResumes:Show()
	else
		blocResumes:Hide()
	end
	local haut = visible and (y - 4) or 0
	blocRecent:ClearAllPoints()
	blocRecent:SetPoint("TOPLEFT", colonneDroite, "TOPLEFT", 0, haut)
	blocRecent:SetPoint("TOPRIGHT", colonneDroite, "TOPRIGHT", 0, haut)
	blocRecent.haut = haut
end

-- Tout sauf le modèle 3D : relu à l'affichage, et un peu après un événement utile.
local function rafraichirDonnees()
	rafraichirBandeau()

	local resume, part, detail, repose = lireNiveau()
	valeurs["Niveau"]:SetText(resume)
	details["Niveau"]:SetText(detail)
	S.ReglerBarre(barres["Niveau"], part, part and (C.Pourcent(part) .. " %") or "", repose and S.BLEU or VIOLET)

	local cuivre = nombre(GetMoney())
	valeurs["Or"]:SetText(cuivre and S.Or(cuivre) or "inconnu")

	local etat, moyenne, pire, piecePire = lireDurabilite()
	valeurs["Durabilité"]:SetText(etat)
	S.ReglerBarre(barres["Durabilité"], moyenne, moyenne and (math.floor(moyenne * 100 + 0.5) .. " %") or "", S.CouleurEtat(moyenne, 0.6, 0.3))

	local sacs, libres, total = lireSacs()
	valeurs["Sacs"]:SetText(sacs)
	if total and total > 0 then
		S.ReglerBarre(barres["Sacs"], (total - libres) / total, ("%d sur %d occupés"):format(total - libres, total), S.CouleurEtat(libres / total, 0.25, 0.1))
	else
		S.ReglerBarre(barres["Sacs"], nil, "", S.GRIS)
	end

	-- Le tableau de bord. `ns.Accueil` vient de modules/Accueil.lua ; sans lui, ses blocs restent cachés.
	local D = ns.Accueil
	if D then
		local attune, gearquest = D.Attune(), D.GearQuest()
		rafraichirMetiers(D.Metiers())
		rafraichirResumes(attune, gearquest)
		rafraichirAFaire(D.AFaire({
			quetes = D.QuetesARendre(),
			durabilite = { moyenne = moyenne, pire = pire, piece = piecePire },
			sacs = { libres = libres, total = total },
			niveau = { niveau = nombre(UnitLevel("player")), xp = nombre(UnitXP("player")), maximum = nombre(UnitXPMax("player")) },
			gearquest = gearquest, attune = attune, objectifs = D.Objectifs(),
		}))
		blocAFaire:Show()
	else
		blocAFaire:Hide()
		rafraichirMetiers(nil)
		rafraichirResumes(nil, nil)
	end

	local donnees = ZantCharDB.chronique
	if type(donnees) ~= "table" then donnees = nil end
	local bilan, bilans = lireSession(donnees)
	texteSession:SetText(phraseSession(bilan))
	details["Or"]:SetText(detailOr(bilan))

	local entrees = donnees and donnees.entrees or {}
	if type(entrees) ~= "table" then entrees = {} end
	local moments = momentsRecents(entrees, RECENTES)
	for i = 1, RECENTES do
		local entree = moments[i]
		recentes[i]:SetText(entree and J.Formater(entree) or "")
		if entree then
			iconeDuMoment(iconesRecentes[i], entree)
			iconesRecentes[i]:Show()
		else
			iconesRecentes[i]:Hide()
		end
	end
	if #entrees == 0 then
		recentes[1]:SetText("La chronique n'a encore rien enregistré pour ce personnage.")
	elseif #moments == 0 then
		recentes[1]:SetText("Rien de marquant pour l'instant : le détail est dans la page Chronique.")
	end

	-- En bref : compteurs de la chronique, zone la plus fréquentée, temps de jeu noté.
	local compteurs = donnees and donnees.compteurs or {}
	bref.mort:SetText("Morts : " .. C.Nombre(compteurs.morts or 0))
	bref.boss:SetText("Boss vaincus : " .. C.Nombre(compteurs.boss or 0))
	local zone = J.ZonesLesPlusLongues(donnees and donnees.zones or {}, 1)[1]
	bref.zone:SetText("Zone la plus fréquentée : " .. (zone and ("%s (%s)"):format(zone.nom, C.Duree(zone.secondes)) or "aucune pour l'instant"))
	local cumul = C.Totaux(bilans)
	-- Le même temps que la page Chronique (toutes les séances, que leur or soit connu ou non).
	local maintenant = ns.Actif("chronique") and nombre(GetServerTime()) or nil
	local temps = J.TempsDeJeu(donnees and donnees.sessions, maintenant)
	bref.session:SetText(("Temps de jeu noté : %s en %d session%s"):format(C.Duree(temps), cumul.sessions, cumul.sessions > 1 and "s" or ""))
end

local function rafraichir()
	rafraichirDonnees()
	rafraichirModele()
end

-- Un événement utile est arrivé : une seule relecture, un peu plus tard, si la page est toujours
-- regardée. En combat, on attend la fin (les lectures peuvent y être secrètes).
local donneesPrevues, donneesARevoir = false, false
local function prevoirDonnees()
	if donneesPrevues or not accueilVisible() then return end
	donneesPrevues = true
	C_Timer.After(DELAI_DONNEES, function()
		donneesPrevues = false
		if not accueilVisible() then return end
		if InCombatLockdown() then
			donneesARevoir = true
			return
		end
		rafraichirDonnees()
	end)
end

ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	if not donneesARevoir then return end
	donneesARevoir = false
	if accueilVisible() then rafraichirDonnees() end
end)
-- QUEST_LOG_UPDATE : QuestLogDocumentation.lua:1373 ; SKILL_LINES_CHANGED : SkillInfoDocumentation.lua:105,
-- écouté par le livre des métiers (Blizzard_ProfessionsBook/Blizzard_ProfessionsBook.lua:19) ;
-- UPDATE_INVENTORY_DURABILITY : PaperDollInfoDocumentation.lua:444 ; BAG_UPDATE_DELAYED :
-- ContainerDocumentation.lua:677 ; PLAYER_XP_UPDATE, PLAYER_LEVEL_UP : UnitDocumentation.lua:3998, 3832 ;
-- PLAYER_MONEY : CurrencyInfoDocumentation.lua:637.
for _, evenement in ipairs({ "QUEST_LOG_UPDATE", "SKILL_LINES_CHANGED", "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED",
	"PLAYER_XP_UPDATE", "PLAYER_LEVEL_UP", "PLAYER_MONEY" }) do
	ns.Ecouter(evenement, prevoirDonnees)
end

local function creerBandeau(cadre)
	bandeau = CreateFrame("Frame", nil, cadre)
	bandeau:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, 0)
	bandeau:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, 0)
	bandeau:SetHeight(HAUTEUR_BANDEAU)
	S.Panneau(bandeau, 0.5)

	-- L'illustration de la classe, rognée à la forme du bandeau ; rien si aucun atlas n'existe.
	local image = bandeau:CreateTexture(nil, "BORDER")
	image:SetAllPoints(bandeau)
	local marges = ns.FENETRE.marges
	local largeur = ns.FENETRE.largeur - ns.FENETRE.barre - marges.gauche - marges.droite
	ns.pageAccueil.illustration = S.Couvrir(image, S.Illustrations(), largeur, HAUTEUR_BANDEAU)

	-- Un voile sombre en bas du bandeau, pour que les textes restent lisibles sur l'image.
	local voile = bandeau:CreateTexture(nil, "ARTWORK")
	voile:SetPoint("BOTTOMLEFT", bandeau, "BOTTOMLEFT", 0, 0)
	voile:SetPoint("BOTTOMRIGHT", bandeau, "BOTTOMRIGHT", 0, 0)
	voile:SetHeight(44)
	voile:SetColorTexture(0, 0, 0, 0.55)

	texteLieu = bandeau:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteLieu:SetPoint("BOTTOMRIGHT", bandeau, "BOTTOMRIGHT", -14, 14)
	texteLieu:SetWidth(360)
	texteLieu:SetJustifyH("RIGHT")
	texteLieu:SetWordWrap(false)
	ns.pageAccueil.lieu = texteLieu

	local zone = bandeau:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
	zone:SetPoint("BOTTOMLEFT", bandeau, "BOTTOMLEFT", 14, 10)
	zone:SetPoint("BOTTOMRIGHT", bandeau, "BOTTOMRIGHT", -390, 10)
	zone:SetJustifyH("LEFT")
	zone:SetWordWrap(false)
	valeurs["Zone"] = zone

	S.Trait(cadre, -HAUTEUR_BANDEAU, 0.5)
end

-- Un texte sur une ligne, entre deux abscisses de `parent` (la droite comptée depuis son bord droit).
local function ligneDeTexte(parent, police, gauche, droite, y, alignement)
	local ligne = parent:CreateFontString(nil, "OVERLAY", police)
	ligne:SetPoint("TOPLEFT", parent, "TOPLEFT", gauche, y)
	ligne:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -droite, y)
	ligne:SetJustifyH(alignement or "LEFT")
	ligne:SetWordWrap(false)
	return ligne
end

-- « À faire maintenant » : cinq lignes au plus, chacune avec son icône. Une ligne qui a une page
-- zant pour en dire plus se clique (elle s'éclaire au survol). Simples Button, rien de sécurisé.
-- Renvoie l'ordonnée où placer la suite.
local function creerAFaire(gauche)
	blocAFaire = CreateFrame("Frame", nil, gauche)
	blocAFaire:SetPoint("TOPLEFT", gauche, "TOPLEFT", 0, 0)
	blocAFaire:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", 0, 0)
	blocAFaire:SetHeight(38 + LIGNES_A_FAIRE * PAS_A_FAIRE)
	S.Titre(blocAFaire, "À faire maintenant", 4, -4, S.ICONES.session)
	local y = -38
	for i = 1, LIGNES_A_FAIRE do
		local bouton = CreateFrame("Button", nil, blocAFaire)
		bouton:SetHeight(PAS_A_FAIRE - 2)
		bouton:SetPoint("TOPLEFT", blocAFaire, "TOPLEFT", 4, y)
		bouton:SetPoint("TOPRIGHT", blocAFaire, "TOPRIGHT", -4, y)
		bouton:SetHighlightTexture(S.SURBRILLANCE, "ADD")
		bouton.icone = bouton:CreateTexture(nil, "ARTWORK")
		bouton.icone:SetSize(18, 18)
		bouton.icone:SetPoint("LEFT", bouton, "LEFT", 4, 0)
		bouton.texte = bouton:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		bouton.texte:SetPoint("LEFT", bouton, "LEFT", 30, 0)
		bouton.texte:SetPoint("RIGHT", bouton, "RIGHT", -4, 0)
		bouton.texte:SetJustifyH("LEFT")
		bouton.texte:SetWordWrap(false)
		bouton:SetScript("OnClick", function(self)
			if self.page then allerA(self.page) end
		end)
		bouton:Hide()
		aFaire[i] = bouton
		y = y - PAS_A_FAIRE
	end
	return y - 10
end

-- « Mes métiers » : six cases sur deux colonnes (icône, nom, barre de niveau), les métiers
-- principaux d'abord, en doré. Renvoie l'ordonnée où placer la suite.
local function creerMetiers(gauche, y, largeur)
	local rangees = math.ceil(CASES_METIERS / 2)
	blocMetiers = CreateFrame("Frame", nil, gauche)
	blocMetiers:SetPoint("TOPLEFT", gauche, "TOPLEFT", 0, y)
	blocMetiers:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", 0, y)
	blocMetiers:SetHeight(38 + rangees * PAS_METIERS)
	S.Titre(blocMetiers, "Mes métiers", 4, 0, ICONE_METIERS)
	texteMetiers = ligneDeTexte(blocMetiers, "GameFontDisable", 8, 4, -40)
	local largeurCase = math.floor((largeur - 8) / 2)
	for i = 1, CASES_METIERS do
		local colonne, rangee = (i - 1) % 2, math.floor((i - 1) / 2)
		local case = CreateFrame("Frame", nil, blocMetiers)
		case:SetSize(largeurCase - 12, PAS_METIERS - 4)
		case:SetPoint("TOPLEFT", blocMetiers, "TOPLEFT", 4 + colonne * largeurCase, -38 - rangee * PAS_METIERS)
		local icone = case:CreateTexture(nil, "ARTWORK")
		icone:SetSize(20, 20)
		icone:SetPoint("LEFT", case, "LEFT", 2, 0)
		local nom = case:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		nom:SetPoint("LEFT", case, "LEFT", 28, 0)
		nom:SetWidth(108)
		nom:SetJustifyH("LEFT")
		nom:SetWordWrap(false)
		local barre = S.Barre(case, 13)
		barre:SetPoint("LEFT", case, "LEFT", 140, 0)
		barre:SetPoint("RIGHT", case, "RIGHT", -2, 0)
		case:Hide()
		metiers[i] = { cadre = case, icone = icone, nom = nom, barre = barre }
	end
	blocMetiers:Hide()
	ns.pageAccueil.blocMetiers, ns.pageAccueil.texteMetiers = blocMetiers, texteMetiers
	return y - 38 - rangees * PAS_METIERS
end

-- « En bref » : quatre chiffres de la chronique, sur deux colonnes.
local function creerBref(gauche, y, largeur)
	S.Titre(gauche, "En bref", 4, y, S.ICONES.chronique)
	local largeurCase = math.floor((largeur - 8) / 2)
	for i, genre in ipairs(BREF) do
		local colonne, rangee = (i - 1) % 2, math.floor((i - 1) / 2)
		local x, hauteur = 4 + colonne * largeurCase, y - 38 - rangee * 22
		local image = gauche:CreateTexture(nil, "ARTWORK")
		image:SetSize(16, 16)
		image:SetPoint("TOPLEFT", gauche, "TOPLEFT", x + 4, hauteur + 2)
		S.Icone(image, S.ICONES[genre])
		local ligne = gauche:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		ligne:SetPoint("TOPLEFT", gauche, "TOPLEFT", x + 26, hauteur)
		ligne:SetWidth(largeurCase - 32)
		ligne:SetJustifyH("LEFT")
		ligne:SetWordWrap(false)
		bref[genre] = ligne
	end
end

-- Un panneau de résumé : titre et icône de l'addon, un petit compte à droite, deux lignes (icône,
-- nom, puis une barre ou un texte). Tout le panneau se clique et mène à la page zant `page`.
local function creerResume(titre, icone, page)
	local panneau = CreateFrame("Button", nil, blocResumes)
	panneau:SetHeight(HAUTEUR_RESUME)
	S.Panneau(panneau, 0.3)
	panneau:SetHighlightTexture(S.SURBRILLANCE, "ADD")
	local image = panneau:CreateTexture(nil, "ARTWORK")
	image:SetSize(18, 18)
	image:SetPoint("TOPLEFT", panneau, "TOPLEFT", 8, -5)
	S.Icone(image, icone)
	panneau.titre = panneau:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	panneau.titre:SetPoint("TOPLEFT", panneau, "TOPLEFT", 32, -7)
	panneau.titre:SetText(titre)
	panneau.compte = panneau:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panneau.compte:SetPoint("TOPRIGHT", panneau, "TOPRIGHT", -8, -9)
	panneau.vide = ligneDeTexte(panneau, "GameFontDisableSmall", 12, 8, -30)
	panneau.lignes = {}
	for i = 1, LIGNES_RESUME do
		local y = -26 - (i - 1) * 17
		local rangee = {}
		rangee.icone = panneau:CreateTexture(nil, "ARTWORK")
		rangee.icone:SetSize(14, 14)
		rangee.icone:SetPoint("TOPLEFT", panneau, "TOPLEFT", 12, y)
		rangee.icone:Hide()
		rangee.nom = panneau:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		rangee.nom:SetPoint("TOPLEFT", panneau, "TOPLEFT", 32, y - 1)
		rangee.nom:SetWidth(190)
		rangee.nom:SetJustifyH("LEFT")
		rangee.nom:SetWordWrap(false)
		rangee.detail = ligneDeTexte(panneau, "GameFontDisableSmall", 228, 8, y - 1, "RIGHT")
		rangee.barre = S.Barre(panneau, 11)
		rangee.barre:SetPoint("TOPLEFT", panneau, "TOPLEFT", 232, y - 1)
		rangee.barre:SetPoint("TOPRIGHT", panneau, "TOPRIGHT", -9, y - 1)
		rangee.barre:Hide()
		panneau.lignes[i] = rangee
	end
	panneau.page = page
	panneau:SetScript("OnClick", function(self) allerA(self.page) end)
	panneau:Hide()
	return panneau
end

-- Les résumés des autres addons, en haut de la colonne de droite. Leur place et leur contenu
-- sont posés à chaque affichage (rafraichirResumes).
local function creerResumes(droite)
	blocResumes = CreateFrame("Frame", nil, droite)
	blocResumes:SetPoint("TOPLEFT", droite, "TOPLEFT", 0, 0)
	blocResumes:SetPoint("TOPRIGHT", droite, "TOPRIGHT", 0, 0)
	blocResumes:SetHeight(HAUT_RESUMES)
	S.Titre(blocResumes, "Donjons et équipement", 4, -4, S.ICONES.branchements)
	resumes.attune = creerResume("Accès aux donjons et aux raids", S.ICONES.donjons, "donjons")
	resumes.gearquest = creerResume("Traques d'équipement", S.ICONES.equipement, "equipement")
	blocResumes:Hide()
	ns.pageAccueil.blocResumes = blocResumes
end

-- « Dernièrement » : la session en cours et les derniers événements de la chronique. Le bloc
-- remonte quand il n'y a aucun résumé au-dessus (rafraichirResumes).
local function creerRecent(droite)
	blocRecent = CreateFrame("Frame", nil, droite)
	blocRecent:SetPoint("TOPLEFT", droite, "TOPLEFT", 0, 0)
	blocRecent:SetPoint("TOPRIGHT", droite, "TOPRIGHT", 0, 0)
	blocRecent:SetHeight(72 + RECENTES * 19)
	S.Titre(blocRecent, "Dernièrement", 4, -4, S.ICONES.session)
	texteSession = blocRecent:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteSession:SetPoint("TOPLEFT", blocRecent, "TOPLEFT", 4, -38)
	texteSession:SetPoint("TOPRIGHT", blocRecent, "TOPRIGHT", -4, -38)
	texteSession:SetHeight(28) -- deux lignes au plus (l'avertissement « module désactivé »)
	texteSession:SetJustifyH("LEFT")
	texteSession:SetJustifyV("TOP")
	ns.pageAccueil.session = texteSession

	local y = -70
	for i = 1, RECENTES do
		local image = blocRecent:CreateTexture(nil, "ARTWORK")
		image:SetSize(15, 15)
		image:SetPoint("TOPLEFT", blocRecent, "TOPLEFT", 4, y + 2)
		image:Hide()
		iconesRecentes[i] = image
		recentes[i] = ligneDeTexte(blocRecent, "GameFontHighlightSmall", 26, 4, y)
		y = y - 19
	end
	ns.pageAccueil.blocRecent = blocRecent
end

local function creer(cadre)
	creerBandeau(cadre)

	-- Deux colonnes sous le bandeau : la droite a une largeur fixe, la gauche prend le reste.
	local droite = CreateFrame("Frame", nil, cadre)
	droite:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, -HAUTEUR_BANDEAU - 12)
	droite:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", 0, 0)
	droite:SetWidth(LARGEUR_DROITE)
	local gauche = CreateFrame("Frame", nil, cadre)
	gauche:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -HAUTEUR_BANDEAU - 12)
	gauche:SetPoint("BOTTOMRIGHT", droite, "BOTTOMLEFT", -ECART_COLONNES, 0)
	colonneDroite = droite
	local marges = ns.FENETRE.marges
	local largeurGauche = ns.FENETRE.largeur - ns.FENETRE.barre - marges.gauche - marges.droite - LARGEUR_DROITE - ECART_COLONNES

	-- Colonne de gauche, en haut : à faire maintenant.
	local y = creerAFaire(gauche)

	-- Mon personnage.
	S.Titre(gauche, "Mon personnage", 4, y, S.ICONES.accueil)
	y = y - 38
	for _, ligne in ipairs(LIGNES) do
		local libelle, icone, avecBarre, avecDetail = ligne[1], ligne[2], ligne[3], ligne[4]

		local image = gauche:CreateTexture(nil, "ARTWORK")
		image:SetSize(32, 32)
		image:SetPoint("TOPLEFT", gauche, "TOPLEFT", 4, y)
		S.Icone(image, S.ICONES[icone])

		local nom = gauche:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		nom:SetPoint("TOPLEFT", gauche, "TOPLEFT", 46, y)
		nom:SetText(libelle)

		local valeur = gauche:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		valeur:SetPoint("TOPLEFT", gauche, "TOPLEFT", 140, y)
		valeur:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", -4, y)
		valeur:SetJustifyH("LEFT")
		valeur:SetWordWrap(false)
		valeurs[libelle] = valeur

		local suite = y - 20
		if avecBarre then
			local barre = S.Barre(gauche, 13)
			barre:SetPoint("TOPLEFT", gauche, "TOPLEFT", 46, suite)
			barre:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", -4, suite)
			barres[libelle] = barre
			suite = suite - 19
		end
		if avecDetail then
			local detail = gauche:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
			detail:SetPoint("TOPLEFT", gauche, "TOPLEFT", 46, suite)
			detail:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", -4, suite)
			detail:SetJustifyH("LEFT")
			detail:SetWordWrap(false)
			details[libelle] = detail
			suite = suite - 14
		end
		y = suite - 10
	end

	-- Mes métiers, puis En bref.
	y = creerMetiers(gauche, y - 2, largeurGauche)
	creerBref(gauche, y - 8, largeurGauche)

	-- Colonne de droite : les résumés des autres addons, la session et les derniers événements de
	-- la chronique, puis le modèle 3D jusqu'au bas de la colonne (environ 400 x 250 pixels à
	-- 1280 x 800 quand les deux résumés sont là ; davantage sinon).
	creerResumes(droite)
	creerRecent(droite)
	creerModele(droite, blocRecent)

	-- GearQuest redessine son suivi à chaque changement de traque (GearQuest.Tracker:Refresh,
	-- GearQuestForever/Tracker.lua:1163) : on en profite pour relire, sans rien remplacer.
	local suivi = ns.Resoudre("GearQuest.Tracker")
	if type(hooksecurefunc) == "function" and type(suivi) == "table" and type(suivi.Refresh) == "function" then
		hooksecurefunc(suivi, "Refresh", prevoirDonnees)
	end
end

ns.Page({ id = "accueil", titre = "Accueil", ordre = 100, creer = creer, afficher = rafraichir })
