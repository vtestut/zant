-- zant, page « Mes personnages » : la fortune et la progression de tous les personnages du
-- compte, d'après les fiches tenues par modules/Personnages.lua (ZantDB.personnages).
-- En haut, trois cartes (fortune du compte, nombre de personnages, plus haut niveau) ; dessous,
-- une ligne par personnage, triable. Le seul bouton qui écrit : « Oublier », avec confirmation
-- dans la ligne. Tous les calculs sont dans modules/PersonnagesRegles.lua.
local _, ns = ...

local R = ns.PersonnagesRegles
local S = ns.Style

local RANGEES = 9        -- personnages par écran ; au-delà, boutons « Précédents » / « Suivants »
local HAUTEUR = 54
local PAS = 58
local Y_LISTE = -184
-- Les grandes images (cartes du haut, classe de chaque ligne) sont affichées à 40 : il leur faut
-- une source d'au moins 64 points de côté, la taille des icônes du jeu, sinon elles sont étirées
-- et floues (constaté en jeu le 23/11/2026 avec les petits atlas « coin-gold » et
-- « groupfinder-icon-class-<classe> », faits pour une ligne de texte).
local TAILLE_ICONE = 40
local COTE_NET = 64
local ICONES = "Interface\\Icons\\"
-- La pile de pièces d'or, icône de 64 que le jeu montre lui-même à 38
-- (Blizzard_FrameXML/Mainline/AlertFrameSystems.xml:867-868, chargé sur ce client).
local ICONE_OR = ICONES .. "INV_Misc_Coin_02"
-- La planche des classes, découpée par CLASS_ICON_TCOORDS (Blizzard_SharedXML/SharedConstants.lua:27-42 ;
-- même emploi : Blizzard_Communities/CommunitiesMemberList.xml:194 et CommunitiesMemberList.lua:1287).
-- Ses coordonnées sont des 256e (127/256, 190/256...) : quatre cases d'environ 64 par rangée.
local PLANCHE_CLASSES = "Interface\\Glues\\CharacterCreate\\UI-CharacterCreate-Classes"
-- Cartes du haut : { id, titre, icône } ; l'icône de « nombre » est la classe du personnage en jeu.
local CARTES = {
	{ "fortune", "Fortune du compte", ICONE_OR },
	{ "nombre", "Personnages", "classe" },
	{ "niveau", "Plus haut niveau", S.ICONES.niveau },
}
local TRIS = {
	{ valeur = "visite", texte = "Dernière visite", sens = { "du plus récent au plus ancien", "du plus ancien au plus récent" } },
	{ valeur = "niveau", texte = "Niveau", sens = { "du plus haut au plus bas", "du plus bas au plus haut" } },
	{ valeur = "or", texte = "Or", sens = { "du plus riche au plus pauvre", "du plus pauvre au plus riche" } },
	{ valeur = "nom", texte = "Nom", sens = { "de A à Z", "de Z à A" } },
}
-- L'icône de la page : Blizzard_ChatFrameBase/Mainline/ChatFrameOverrides.lua:621, puis
-- Blizzard_Communities/CommunitiesFrame.lua:1439.
local ICONE = { "friendslist-recentallies-yellow", "Interface\\Icons\\Achievement_General_StayClassy" }

local rangees = {}  -- [i] = la ligne (cadre et ses textes)
local cartes = {}   -- [id] = { valeur = , detail = }
local etat = { tri = "visite", inverse = false, ecran = 1, aConfirmer = nil }
local selecteur, texteTri, texteEtat, boutonAvant, boutonApres, texteEcran
local rafraichir

-- Accès pour les essais à blanc.
ns.pagePersonnages = { rangees = rangees, cartes = cartes, etat = etat }

-- La couleur d'une classe d'après son jeton (« DRUID ») : RAID_CLASS_COLORS,
-- Blizzard_SharedXML/ClassColors.lua:1. Inconnue : l'or des titres.
local function couleurDeClasse(jeton)
	local couleurs = ns.Resoudre("RAID_CLASS_COLORS")
	local couleur = type(jeton) == "string" and type(couleurs) == "table" and couleurs[jeton]
	if type(couleur) == "table" and S.Nombre(couleur.r) and S.Nombre(couleur.g) and S.Nombre(couleur.b) then
		return couleur.r, couleur.g, couleur.b
	end
	return S.OR[1], S.OR[2], S.OR[3]
end

-- Vrai si l'atlas existe sur ce client et mesure au moins COTE_NET de côté
-- (`width` et `height` de C_Texture.GetAtlasInfo : TextureUtilsDocumentation.lua:207-212).
local function atlasNet(nom)
	local info = S.AtlasInfo(nom)
	if not info then return false end
	local largeur, hauteur = S.Nombre(info.width), S.Nombre(info.height)
	return largeur ~= nil and hauteur ~= nil and largeur >= COTE_NET and hauteur >= COTE_NET
end

-- Pose l'icône d'une classe d'après son jeton (« DRUID ») et renvoie ce qui a été posé. Dans l'ordre :
-- 1. le grand atlas rond « classicon-<classe> » (GetClassAtlas, SharedConstants.lua:44-46 ; employé
--    par Blizzard_CharacterCreate/Camelot/Blizzard_CharacterCreate.lua:1133), s'il est assez grand ;
-- 2. la case de la classe dans la planche des classes ;
-- 3. le petit atlas « groupfinder-icon-class-<classe> »
--    (Blizzard_GroupFinder_VanillaStyle/Blizzard_LFGVanilla_Browse.lua:24) ; sinon le point d'interrogation.
local function poserIconeDeClasse(texture, jeton)
	if type(jeton) ~= "string" then return S.Icone(texture, {}) end
	local atlas = "classicon-" .. jeton:lower()
	if atlasNet(atlas) then
		texture:SetAtlas(atlas)
		return atlas
	end
	local planche = ns.Resoudre("CLASS_ICON_TCOORDS")
	local c = type(planche) == "table" and planche[jeton]
	if type(c) == "table" and S.Nombre(c[1]) and S.Nombre(c[2]) and S.Nombre(c[3]) and S.Nombre(c[4]) then
		texture:SetTexture(PLANCHE_CLASSES)
		texture:SetTexCoord(c[1], c[2], c[3], c[4])
		return PLANCHE_CLASSES
	end
	return S.Icone(texture, "groupfinder-icon-class-" .. jeton:lower())
end

local function joindre(separateur, ...)
	local morceaux = {}
	for i = 1, select("#", ...) do
		local morceau = (select(i, ...))
		if type(morceau) == "string" and morceau ~= "" then morceaux[#morceaux + 1] = morceau end
	end
	return table.concat(morceaux, separateur)
end

local function pluriel(n, mot) return ("%d %s%s"):format(n, mot, n > 1 and "s" or "") end

local function sensDuTri()
	for _, tri in ipairs(TRIS) do
		if tri.valeur == etat.tri then return tri.texte, tri.sens[etat.inverse and 2 or 1] end
	end
	return "", ""
end

---------------------------------------------------------------------------
-- Remplissage
---------------------------------------------------------------------------
local function remplirCartes(total)
	if total.personnages == 0 then
		cartes.fortune.valeur:SetText("—")
		cartes.fortune.detail:SetText("aucun personnage connu")
	else
		cartes.fortune.valeur:SetText(S.Or(total.cuivre))
		local detail = "sur " .. pluriel(total.personnages - total.sansOr, "personnage")
		if total.sansOr > 0 then detail = detail .. " (or inconnu pour " .. total.sansOr .. ")" end
		cartes.fortune.detail:SetText(detail)
	end

	cartes.nombre.valeur:SetText(tostring(total.personnages))
	cartes.nombre.detail:SetText(total.niveaux > 0 and (total.niveaux .. (total.niveaux > 1 and " niveaux" or " niveau") .. " en tout") or "")

	local haut = total.plusHaut
	if haut then
		cartes.niveau.valeur:SetText("Niveau " .. haut.niveau)
		cartes.niveau.detail:SetText(haut.nom or "")
	else
		cartes.niveau.valeur:SetText("—")
		cartes.niveau.detail:SetText("")
	end
end

local function remplirRangee(rangee, element, cleCourante, maintenant)
	local fiche, courant = element.fiche, element.cle == cleCourante
	rangee.cle = element.cle
	rangee.iconePosee = poserIconeDeClasse(rangee.icone, fiche.classeJeton)
	rangee.nom:SetText(fiche.nom or "?")
	rangee.nom:SetTextColor(couleurDeClasse(fiche.classeJeton))
	rangee.identite:SetText(joindre(" — ", joindre(" ", fiche.race, fiche.classe), fiche.royaume))

	rangee.niveau:SetText(fiche.niveau and ("Niveau " .. fiche.niveau) or "Niveau ?")
	S.ReglerBarre(rangee.barre, R.PartXP(fiche), R.TexteXP(fiche), R.PartRepos(fiche) and S.BLEU or { 0.6, 0.2, 0.8 })
	rangee.objets:SetText(fiche.objets and ("objets : niveau " .. fiche.objets) or "")

	rangee.fortune:SetText(fiche.cuivre and S.Or(fiche.cuivre) or "or inconnu")
	rangee.metiers:SetText(joindre(" — ", R.TexteMetiers(fiche.metiers),
		R.TempsJoue(fiche.joue) and ("joué " .. R.TempsJoue(fiche.joue)) or nil))

	rangee.zone:SetText(fiche.zone or "")
	if courant then
		rangee.vu:SetText("|cff50e050en jeu en ce moment|r")
	else
		local ilYA = R.IlYA(maintenant, fiche.vu)
		rangee.vu:SetText(ilYA and ("vu " .. ilYA) or "dernière visite inconnue")
	end

	-- Le personnage en jeu : fond éclairé et filet doré ; il ne s'oublie pas.
	rangee.courant = courant
	if courant then rangee.eclat:Show() rangee.filet:Show() else rangee.eclat:Hide() rangee.filet:Hide() end
	local confirme = etat.aConfirmer == element.cle and not courant
	rangee.confirme = confirme
	if confirme then
		-- La question prend la place de la zone, le temps de répondre.
		rangee.zone:Hide()
		rangee.vu:Hide()
		rangee.oublier:Hide()
		rangee.question:Show()
		rangee.oui:Show()
		rangee.non:Show()
	else
		rangee.zone:Show()
		rangee.vu:Show()
		rangee.question:Hide()
		rangee.oui:Hide()
		rangee.non:Hide()
		if courant then rangee.oublier:Hide() else rangee.oublier:Show() end
	end
	rangee.cadre:Show()
end

rafraichir = function()
	-- Le personnage en jeu d'abord : sa fiche est à jour au moment où on regarde.
	ns.Personnages.Relever()
	local personnages = type(ZantDB.personnages) == "table" and ZantDB.personnages or {}
	local cleCourante = ns.Personnages.CleCourante()
	local maintenant = S.Nombre(GetServerTime())
	local liste = R.Liste(personnages, etat.tri, etat.inverse)
	local total = R.Totaux(personnages)
	remplirCartes(total)

	-- Une demande d'oubli ne survit pas à la disparition de la fiche.
	if etat.aConfirmer and type(personnages[etat.aConfirmer]) ~= "table" then etat.aConfirmer = nil end

	local ecrans = math.max(1, math.ceil(#liste / RANGEES))
	etat.ecran = math.min(math.max(etat.ecran, 1), ecrans)
	etat.ecrans = ecrans
	local debut = (etat.ecran - 1) * RANGEES
	for i = 1, RANGEES do
		local element = liste[debut + i]
		if element then
			remplirRangee(rangees[i], element, cleCourante, maintenant)
		else
			rangees[i].cle = nil
			rangees[i].cadre:Hide()
		end
	end
	if ecrans > 1 then
		texteEcran:SetText(("Écran %d sur %d"):format(etat.ecran, ecrans))
		boutonAvant:Show()
		boutonApres:Show()
		boutonAvant:SetEnabled(etat.ecran > 1)
		boutonApres:SetEnabled(etat.ecran < ecrans)
	else
		texteEcran:SetText("")
		boutonAvant:Hide()
		boutonApres:Hide()
	end

	selecteur:Regler(etat.tri)
	local titre, sens = sensDuTri()
	texteTri:SetText(titre .. " : " .. sens .. ". Clique encore sur le même bouton pour inverser.")

	local lignes = {}
	if not ns.Actif("personnages") then
		lignes[#lignes + 1] = "|cffffaa00Le module « Mes personnages » est désactivé (page « Réglages et santé ») : les fiches ne sont plus mises à jour.|r"
	end
	if total.personnages <= 1 then
		lignes[#lignes + 1] = "|cffffd100Un personnage n'apparaît ici qu'après s'être connecté une fois avec zant.|r Connecte tes autres personnages, un par un : ils s'ajouteront tout seuls."
	end
	lignes[#lignes + 1] = "Chaque fiche montre l'état du personnage à sa dernière visite. « Oublier » retire la fiche d'un personnage supprimé ; s'il se reconnecte, il revient."
	texteEtat:SetText(table.concat(lignes, "\n"))
end
ns.pagePersonnages.Rafraichir = rafraichir

---------------------------------------------------------------------------
-- Actions
---------------------------------------------------------------------------
local function choisirTri(valeur)
	if etat.tri == valeur then
		etat.inverse = not etat.inverse
	else
		etat.tri, etat.inverse = valeur, false
	end
	etat.ecran = 1
	rafraichir()
end

local function changerEcran(pas)
	etat.ecran = etat.ecran + pas
	etat.aConfirmer = nil
	rafraichir()
end

---------------------------------------------------------------------------
-- Création
---------------------------------------------------------------------------
local function creerCartes(cadre, y)
	local marges = ns.FENETRE.marges
	local largeur = ns.FENETRE.largeur - ns.FENETRE.barre - marges.gauche - marges.droite
	local ecart = 14
	local largeurCarte = math.floor((largeur - 10 - 2 * ecart) / #CARTES)
	for i, definition in ipairs(CARTES) do
		local carte = CreateFrame("Frame", nil, cadre)
		carte:SetSize(largeurCarte, 84)
		carte:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4 + (i - 1) * (largeurCarte + ecart), y)
		S.Panneau(carte, 0.4)
		local filet = carte:CreateTexture(nil, "ARTWORK")
		filet:SetPoint("TOPLEFT", carte, "TOPLEFT", 0, 0)
		filet:SetPoint("TOPRIGHT", carte, "TOPRIGHT", 0, 0)
		filet:SetHeight(2)
		filet:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.6)

		local icone = carte:CreateTexture(nil, "ARTWORK")
		icone:SetSize(TAILLE_ICONE, TAILLE_ICONE)
		icone:SetPoint("LEFT", carte, "LEFT", 14, 0)
		local posee
		if definition[3] == "classe" then
			-- La classe du personnage en jeu ; illisible : l'icône de repli de l'Accueil.
			local _, jeton = S.Classe()
			if jeton then posee = poserIconeDeClasse(icone, jeton) else posee = S.Icone(icone, ICONES .. "Achievement_General_StayClassy") end
		else
			posee = S.Icone(icone, definition[3])
		end

		local titre = carte:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		titre:SetPoint("TOPLEFT", carte, "TOPLEFT", 68, -10)
		titre:SetText(definition[2])

		local valeur = carte:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
		valeur:SetPoint("TOPLEFT", carte, "TOPLEFT", 68, -30)
		valeur:SetPoint("TOPRIGHT", carte, "TOPRIGHT", -8, -30)
		valeur:SetJustifyH("LEFT")
		valeur:SetWordWrap(false)

		local detail = carte:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		detail:SetPoint("TOPLEFT", carte, "TOPLEFT", 68, -56)
		detail:SetPoint("TOPRIGHT", carte, "TOPRIGHT", -8, -56)
		detail:SetJustifyH("LEFT")
		detail:SetWordWrap(false)

		cartes[definition[1]] = { valeur = valeur, detail = detail, icone = icone, iconePosee = posee }
	end
end

local function texteDe(parent, police, x, y, largeur)
	local texte = parent:CreateFontString(nil, "OVERLAY", police)
	texte:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	texte:SetWidth(largeur)
	texte:SetJustifyH("LEFT")
	texte:SetWordWrap(false)
	return texte
end

-- Un petit bouton du jeu (UIPanelButtonTemplate : Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:315).
local function bouton(parent, texte, largeur, surClic)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(largeur, 20)
	b:SetText(texte)
	b:SetScript("OnClick", surClic)
	return b
end

local function creerRangee(cadre, y)
	local rangee = {}
	local ligne = CreateFrame("Frame", nil, cadre)
	ligne:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4, y)
	ligne:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, y)
	ligne:SetHeight(HAUTEUR)
	S.Panneau(ligne, 0.35)
	rangee.cadre = ligne

	rangee.eclat = ligne:CreateTexture(nil, "BACKGROUND", nil, 1)
	rangee.eclat:SetAllPoints(ligne)
	rangee.eclat:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.12)
	rangee.filet = ligne:CreateTexture(nil, "ARTWORK")
	rangee.filet:SetPoint("TOPLEFT", ligne, "TOPLEFT", 0, 0)
	rangee.filet:SetPoint("BOTTOMLEFT", ligne, "BOTTOMLEFT", 0, 0)
	rangee.filet:SetWidth(3)
	rangee.filet:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 1)

	rangee.icone = ligne:CreateTexture(nil, "ARTWORK")
	rangee.icone:SetSize(TAILLE_ICONE, TAILLE_ICONE)
	rangee.icone:SetPoint("LEFT", ligne, "LEFT", 12, 0)

	rangee.nom = texteDe(ligne, "GameFontNormalLarge", 62, -8, 250)
	rangee.identite = texteDe(ligne, "GameFontHighlightSmall", 62, -32, 250)

	rangee.niveau = texteDe(ligne, "GameFontHighlight", 324, -8, 80)
	rangee.objets = texteDe(ligne, "GameFontDisableSmall", 408, -10, 120)
	rangee.barre = S.Barre(ligne, 14)
	rangee.barre:SetPoint("TOPLEFT", ligne, "TOPLEFT", 324, -31)
	rangee.barre:SetWidth(200)

	rangee.fortune = texteDe(ligne, "GameFontHighlight", 544, -8, 190)
	rangee.metiers = texteDe(ligne, "GameFontHighlightSmall", 544, -32, 220)

	rangee.zone = texteDe(ligne, "GameFontHighlight", 774, -8, 150)
	rangee.vu = texteDe(ligne, "GameFontDisableSmall", 774, -32, 150)

	-- Oubli : un bouton discret, puis la question et « Oui » / « Non » dans la ligne même.
	rangee.oublier = bouton(ligne, "Oublier", 70, function()
		etat.aConfirmer = rangee.cle
		rafraichir()
	end)
	rangee.oublier:SetPoint("RIGHT", ligne, "RIGHT", -8, 0)
	rangee.oublier:SetAlpha(0.7)
	rangee.question = ligne:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	rangee.question:SetPoint("TOPRIGHT", ligne, "TOPRIGHT", -8, -7)
	rangee.question:SetText("Oublier ce personnage ?")
	rangee.non = bouton(ligne, "Non", 46, function()
		etat.aConfirmer = nil
		rafraichir()
	end)
	rangee.non:SetPoint("BOTTOMRIGHT", ligne, "BOTTOMRIGHT", -8, 6)
	rangee.oui = bouton(ligne, "Oui", 46, function()
		if rangee.cle and etat.aConfirmer == rangee.cle then ns.Personnages.Oublier(rangee.cle) end
		etat.aConfirmer = nil
		rafraichir()
	end)
	rangee.oui:SetPoint("RIGHT", rangee.non, "LEFT", -6, 0)
	return rangee
end

local function creer(cadre)
	S.Titre(cadre, "Mes personnages", 4, -4, ICONE)
	local aide = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -10)
	aide:SetText("Fortune et progression de tous tes personnages. La page se remplit toute seule.")

	creerCartes(cadre, -42)

	S.Titre(cadre, "Personnages", 4, -144, S.ICONES.accueil)
	local choix = {}
	for i, tri in ipairs(TRIS) do choix[i] = { valeur = tri.valeur, texte = tri.texte } end
	selecteur = S.Selecteur(cadre, { choix = choix, largeur = 440, hauteur = 22, surChoix = choisirTri })
	selecteur:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -142)
	ns.pagePersonnages.selecteur = selecteur
	texteTri = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	texteTri:SetPoint("RIGHT", selecteur, "LEFT", -10, 0)
	texteTri:SetJustifyH("RIGHT")

	for i = 1, RANGEES do
		rangees[i] = creerRangee(cadre, Y_LISTE - (i - 1) * PAS)
		rangees[i].cadre:Hide()
	end

	local bas = Y_LISTE - RANGEES * PAS
	boutonAvant = bouton(cadre, "Précédents", 100, function() changerEcran(-1) end)
	boutonAvant:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -118, bas)
	boutonApres = bouton(cadre, "Suivants", 100, function() changerEcran(1) end)
	boutonApres:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, bas)
	texteEcran = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	texteEcran:SetPoint("RIGHT", boutonAvant, "LEFT", -10, 0)
	ns.pagePersonnages.boutonAvant, ns.pagePersonnages.boutonApres = boutonAvant, boutonApres

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEtat:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4, bas - 2)
	texteEtat:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -330, bas - 2)
	texteEtat:SetJustifyH("LEFT")
	ns.pagePersonnages.texteEtat = texteEtat
end

-- Quitter la page annule une demande d'oubli restée sans réponse.
local function cacher()
	etat.aConfirmer = nil
end

ns.Page({ id = "personnages", titre = "Mes personnages", ordre = 260, groupe = "personnage", icone = ICONE,
	creer = creer, afficher = rafraichir, cacher = cacher })
