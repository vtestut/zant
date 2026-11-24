-- zant, page « Carte et minimap » : ce que les autres addons (et le jeu) dessinent sur la carte
-- du monde et sur la minimap, en grille compacte. Une rangée par CHOSE QU'ON VOIT, avec l'icône
-- qu'elle a en jeu, et sur la même rangée un petit interrupteur par addon qui l'affiche : deux
-- interrupteurs verts sur une rangée, c'est un doublon. Les rangées sont rangées en familles
-- repliables ; la dernière, « Tailles et distances », porte des réglages à crans (- valeur +).
-- Les précisions passent dans l'infobulle de la rangée.
-- La page ne fait que lire, sauf au clic : tout passe alors par CarteActions.lua (noté et
-- annulable). Les textes, le regroupement et la disposition viennent de Carte.lua (fonctions
-- pures). Aucune dimension de fenêtre en dur : tout se déduit de la taille réelle de la page.
local _, ns = ...

local S = ns.Sources
local C = ns.Carte
local A = ns.CarteActions

local ONGLETS = {
	{ id = "carte", titre = "Carte du monde",
		accroche = "Sur la grande carte (touche M) : une rangée par chose, un interrupteur par addon. Deux verts sur une rangée : un doublon. Survole pour les détails." },
	{ id = "minimap", titre = "Minimap",
		accroche = "Sur la minimap : une rangée par chose, un interrupteur par addon. Deux verts sur une rangée : un doublon. Survole pour les détails." },
}

-- Les polices, toutes du jeu (Blizzard_Fonts_Shared/Shared/FontStyles.xml ; tailles dans
-- Blizzard_Fonts_Shared/Shared/Fonts.xml). Un cran au-dessus de la première version, jugée trop
-- petite en jeu : les rangées passent de 10 à 12, les titres de famille de 12 à 14.
local POLICES = {
	rangee = "GameFontHighlight",       -- FontStyles.xml:62, blanc, hérite de GameFontNormal (:50) = SystemFont_Shadow_Med1, 12 (Fonts.xml:275-277)
	famille = "GameFontNormalMed2",     -- FontStyles.xml:251, doré, SystemFont_Shadow_Med2, 14 (Fonts.xml:328-330)
	discret = "GameFontDisable",        -- FontStyles.xml:86, gris, hérite de GameFontNormal : 12
	aide = "GameFontHighlightSmall2",   -- FontStyles.xml:281, SystemFont_Small2, 11 (Fonts.xml:151-153) : accroche et légende
}
-- À cette taille la grille dépliée ne tient plus tout entière dans la fenêtre de 1280 x 800 (il
-- manque deux rangées sur la carte ; la minimap tient) : elle défile, à la molette ou à la barre de
-- droite, plutôt que d'être tassée. Replier une famille suffit à tout revoir d'un coup.
local HAUT, BAS = 72, 26               -- place prise par l'en-tête et par le message du bas
local LARGEUR_BARRE = 22               -- barre de défilement, à droite de la grille
local LARGEUR_CASE = 34                -- une case : un interrupteur de 30 sur 14
local LARGEUR_VALEUR = 52              -- la valeur d'un cran, entre ses boutons - et +
local COTE_ICONE = 18                  -- l'icône d'une rangée, le logo d'une tuile
local DEBUT_NOM = COTE_ICONE + 6       -- où commence le nom, après l'icône
local COTE_BOUTON = 18                 -- les petits boutons - et +
-- Hauteurs, et de quoi choisir le nombre de colonnes d'une famille sans couper ses noms (voir
-- Carte.lua, DisposerGrille). lettre : largeur moyenne d'une lettre en taille 12, estimée large
-- (hors du jeu on ne peut pas mesurer un texte) ; marge : une rangée est plus étroite de 6 que sa
-- colonne, et son nom laisse DEBUT_NOM + 4 à l'icône.
local MESURES = { entete = 22, rangee = 23, note = 18, colonne = 300, maximum = 3, etroite = 240, maximumEtroit = 4,
	lettre = 6.5, marge = DEBUT_NOM + 10, case = LARGEUR_CASE, cran = LARGEUR_VALEUR + 2 * COTE_BOUTON + 8 }
local PAS_MOLETTE = MESURES.rangee * 2 -- un cran de molette : deux rangées
-- Le trait entre deux colonnes : doré (la couleur des titres), très atténué.
local TRAIT = { 1, 0.82, 0, 0.22 }
local TONS = { vert = { 0.55, 1, 0.55 }, gris = { 0.65, 0.65, 0.65 }, orange = { 1, 0.67, 0 }, blanc = { 0.9, 0.9, 0.9 } }
-- Le curseur des barres de défilement du jeu (Blizzard_SharedXML/HybridScrollFrame.xml:43-46).
local CURSEUR = "Interface\\Buttons\\UI-ScrollBar-Knob"
-- Icône de la page : Blizzard_AdventureMap/Blizzard_AdventureMap.lua:11.
local ICONE = "Interface\\Icons\\INV_Misc_Map02"

local onglet = "carte"
local cadrePage
local entetes, rangees, tuiles, notes, traits = {}, {}, {}, {}, {} -- cadres réutilisés, créés à la demande
local boutonsOnglets = {}                              -- [id] = bouton
local accroche, legende, annuler, texteMessage
local liste = { position = 0, maximum = 0, contenu = 0, vue = 0 } -- zone, cadre (contenu), barre
local survolee                                         -- la rangée ou la tuile sous la souris
local rafraichir

-- Accès pour les essais à blanc. cases : [id de ligne] = case affichée ; crans : [id] = tuile ;
-- familles : [id] = en-tête ; visibles : les rangées affichées ; textes : les notes affichées ;
-- traits : les séparateurs affichés ({ famille, x, y, hauteur, texture }) ; reserveTraits : toutes
-- leurs textures ; places, largeurListe : la disposition en cours ; mesures, polices : celles de la page.
local page = { onglets = boutonsOnglets, liste = liste, cases = {}, crans = {}, familles = {}, visibles = {}, textes = {},
	traits = {}, reserveTraits = traits, mesures = MESURES, polices = POLICES }
ns.pageCarte = page

-- La valeur si elle est lisible et du bon type, sinon nil (une valeur secrète ne se compare pas).
local function lisible(valeur, sorte)
	if issecretvalue ~= nil and issecretvalue(valeur) then return nil end
	if type(valeur) ~= sorte then return nil end
	return valeur
end

-- Taille réelle de la page ; tant que le jeu ne l'a pas calculée, on la déduit de ns.FENETRE
-- (fenêtre, barre latérale et marges de la zone de contenu, tenues par Fenetre.lua).
local function taille()
	local largeur, hauteur = lisible(cadrePage:GetWidth(), "number"), lisible(cadrePage:GetHeight(), "number")
	local f = ns.FENETRE
	local marges = f.marges or { gauche = 16, haut = 34, droite = 14, bas = 14 }
	if not largeur or largeur < 1 then largeur = f.largeur - f.barre - marges.gauche - marges.droite end
	if not hauteur or hauteur < 1 then hauteur = f.hauteur - marges.haut - marges.bas end
	return largeur, hauteur
end

local function vider(t)
	for cle in pairs(t) do t[cle] = nil end
end

---------------------------------------------------------------------------
-- Défilement : un ScrollFrame simple, la molette, et un curseur (Slider) à droite. La barre ne
-- se montre que s'il y a de quoi défiler (grille dépliée à 1280 x 800, ou petite fenêtre).
-- Même technique que PageSources.lua (Blizzard_SharedXML/SecureScrollTemplates.lua:23-25, 54-62).
---------------------------------------------------------------------------
local enReglage = false -- vrai pendant qu'on pose nous-mêmes la valeur du curseur

local function defiler(position)
	liste.position, liste.maximum = S.Borner(position, liste.contenu, liste.vue)
	liste.zone:SetVerticalScroll(liste.position)
	enReglage = true
	liste.barre:SetMinMaxValues(0, liste.maximum)
	liste.barre:SetValue(liste.position)
	enReglage = false
	liste.barre:SetShown(liste.maximum > 0)
end

local function creerListe(cadre)
	liste.zone = CreateFrame("ScrollFrame", nil, cadre)
	liste.zone:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -HAUT)
	liste.cadre = CreateFrame("Frame", nil, liste.zone)
	liste.cadre:SetSize(1, 1)
	liste.zone:SetScrollChild(liste.cadre)
	liste.zone:EnableMouseWheel(true)
	-- sens : 1 molette vers le haut, -1 vers le bas.
	liste.zone:SetScript("OnMouseWheel", function(_, sens)
		sens = lisible(sens, "number")
		if sens then defiler(liste.position - sens * PAS_MOLETTE) end
	end)

	local barre = CreateFrame("Slider", nil, cadre)
	barre:SetOrientation("VERTICAL")
	barre:SetWidth(16)
	barre:SetPoint("TOPLEFT", liste.zone, "TOPRIGHT", 4, 0)
	barre:SetPoint("BOTTOMLEFT", liste.zone, "BOTTOMRIGHT", 4, 0)
	barre:EnableMouse(true)
	local rail = barre:CreateTexture(nil, "BACKGROUND")
	rail:SetAllPoints()
	rail:SetColorTexture(0, 0, 0, 0.45)
	barre:SetThumbTexture(CURSEUR)
	local curseur = barre:GetThumbTexture()
	if curseur then
		curseur:SetSize(18, 24)
		curseur:SetTexCoord(0.20, 0.80, 0.125, 0.875)
	end
	barre:SetMinMaxValues(0, 0)
	barre:SetValue(0)
	barre:SetScript("OnValueChanged", function(_, valeur)
		valeur = lisible(valeur, "number")
		if valeur and not enReglage then defiler(valeur) end
	end)
	liste.barre = barre
end

---------------------------------------------------------------------------
-- Images : l'icône d'une chose (celle qu'on voit en jeu) et le logo d'un addon
---------------------------------------------------------------------------
local atlasConnus = {} -- [nom] = vrai ou faux, demandé une seule fois au jeu

-- Un atlas existe-t-il sur ce client ? (C_Texture.GetAtlasInfo ne renvoie rien sinon.)
local function atlasExiste(nom)
	if atlasConnus[nom] == nil then
		-- TextureUtilsDocumentation.lua:75 ; cherchée par son chemin : absente, aucun atlas n'est pris.
		local demander = S.Suivre(_G, { "C_Texture", "GetAtlasInfo" })
		atlasConnus[nom] = type(demander) == "function" and demander(nom) ~= nil
	end
	return atlasConnus[nom]
end

-- Pose sur `texture` la première image utilisable de la liste C.ICONES[cle] : un atlas s'il
-- existe, un fichier si le jeu l'accepte (SetTexture renvoie false pour un fichier absent), et
-- le fichier d'un autre addon seulement si cet addon est chargé. Renvoie ce qui a été posé.
local function poserIcone(texture, cle)
	for _, candidat in ipairs(C.ICONES[cle] or {}) do
		if candidat.atlas then
			if atlasExiste(candidat.atlas) then
				texture:SetAtlas(candidat.atlas)
				return "atlas:" .. candidat.atlas
			end
		elseif not candidat.addon or C_AddOns.IsAddOnLoaded(candidat.addon) then
			texture:SetTexCoord(0, 1, 0, 1) -- un atlas posé avant aurait laissé son découpage
			if texture:SetTexture(candidat.texture) ~= false then return candidat.texture end
		end
	end
	texture:SetTexCoord(0, 1, 0, 1)
	texture:SetTexture(C.ICONE_INCONNUE)
	return C.ICONE_INCONNUE
end

-- Logo d'un addon, tel qu'il le déclare lui-même (AddonList.lua:390 fait de même) ; nil sinon
-- (et nil pour la colonne « autre », qui n'est pas un addon).
local function logo(addon)
	if not addon or addon == "autre" or not C_AddOns.GetAddOnMetadata or not C_AddOns.IsAddOnLoaded(addon) then return nil end
	local texture = lisible(C_AddOns.GetAddOnMetadata(addon, "IconTexture"), "string")
	if not texture or texture == "" then return nil end
	return texture
end

---------------------------------------------------------------------------
-- Infobulle
---------------------------------------------------------------------------
local function montrerInfobulle(objet)
	local titre, lignes
	if objet.rangee then
		titre, lignes = C.InfobulleRangee(objet.rangee, objet.presentations)
	elseif objet.cran then
		local texte
		titre, texte = C.PresenterCran(objet.cran, objet.etat, objet.pret)
		lignes = {}
		for i, ligne in ipairs(texte) do lignes[i] = { ligne } end
	else
		return
	end
	GameTooltip:SetOwner(objet.cadre, "ANCHOR_RIGHT")
	GameTooltip:SetText(titre, 1, 0.82, 0)
	for _, ligne in ipairs(lignes) do
		local ton = TONS[ligne[2] or "blanc"] or TONS.blanc
		GameTooltip:AddLine(ligne[1], ton[1], ton[2], ton[3], true)
	end
	GameTooltip:Show()
end

-- Le survol d'un cadre (ou d'un bouton posé dessus) montre l'infobulle de `objet`.
local function survoler(cadre, objet)
	-- Un bouton grisé garde son infobulle (SimpleButtonAPIDocumentation.lua:403).
	if cadre.SetMotionScriptsWhileDisabled then cadre:SetMotionScriptsWhileDisabled(true) end
	cadre:HookScript("OnEnter", function()
		survolee = objet
		montrerInfobulle(objet)
	end)
	cadre:HookScript("OnLeave", function()
		survolee = nil
		GameTooltip:Hide()
	end)
end

local function apresClic(message)
	rafraichir()
	texteMessage:SetText(message)
	-- L'infobulle ouverte disait l'état d'avant le clic.
	if survolee and survolee.cadre:IsShown() and (survolee.rangee or survolee.cran) then montrerInfobulle(survolee) end
end

---------------------------------------------------------------------------
-- Petits contrôles
---------------------------------------------------------------------------

-- L'interrupteur d'une case. On prend le composant commun de la fenêtre (ns.Style.Interrupteur)
-- s'il existe ; sinon un dessin à nous : vert à droite = affiché, rouge à gauche = caché.
-- Dans les deux cas : b:Regler(affiché), b:Activer(utilisable).
local function creerInterrupteur(parent, surClic)
	local commun = ns.Style and ns.Style.Interrupteur
	if type(commun) == "function" then
		local b = commun(parent, { largeur = 30, hauteur = 14, texteOui = "", texteNon = "", non = "rouge", surClic = surClic })
		if type(b) == "table" and type(b.Regler) == "function" and type(b.Activer) == "function" then return b, true end
	end
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(30, 14)
	local fond = b:CreateTexture(nil, "BACKGROUND")
	fond:SetAllPoints()
	local pastille = b:CreateTexture(nil, "ARTWORK")
	pastille:SetSize(10, 10)
	local survol = b:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints()
	survol:SetColorTexture(1, 1, 1, 0.18)
	local allume, utilisable = false, true
	local function dessiner()
		local force = utilisable and 1 or 0.4
		pastille:ClearAllPoints()
		pastille:SetColorTexture(0.92, 0.92, 0.92, force)
		if allume then
			fond:SetColorTexture(0.10, 0.55, 0.16, force)
			pastille:SetPoint("RIGHT", -2, 0)
		else
			fond:SetColorTexture(0.58, 0.13, 0.10, force)
			pastille:SetPoint("LEFT", 2, 0)
		end
	end
	function b:Regler(etat)
		allume = etat and true or false
		dessiner()
	end
	function b:Activer(oui)
		utilisable = oui and true or false
		self:SetEnabled(utilisable)
		dessiner()
	end
	b:SetScript("OnClick", function(self) surClic(self) end)
	return b, false
end

-- Un petit bouton carré à texte (« - », « + », « ... »).
local function petitBouton(parent, texte, largeur, surClic)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(largeur, COTE_BOUTON)
	local fond = b:CreateTexture(nil, "BACKGROUND")
	fond:SetAllPoints()
	fond:SetColorTexture(0.28, 0.28, 0.28, 1)
	local survol = b:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints()
	survol:SetColorTexture(1, 1, 1, 0.2)
	local ecrit = b:CreateFontString(nil, "OVERLAY", POLICES.rangee)
	ecrit:SetPoint("CENTER", 0, 0)
	ecrit:SetText(texte)
	function b:Activer(oui)
		self:SetEnabled(oui and true or false)
		if oui then
			ecrit:SetTextColor(1, 1, 1)
			fond:SetColorTexture(0.28, 0.28, 0.28, 1)
		else
			ecrit:SetTextColor(0.45, 0.45, 0.45)
			fond:SetColorTexture(0.16, 0.16, 0.16, 1)
		end
	end
	b:SetScript("OnClick", surClic)
	return b
end

---------------------------------------------------------------------------
-- Les en-têtes de famille
---------------------------------------------------------------------------
local function creerEntete()
	local e = { logos = {} }
	e.cadre = CreateFrame("Button", nil, liste.cadre)
	e.cadre:SetHeight(MESURES.entete - 2)
	e.fond = e.cadre:CreateTexture(nil, "BACKGROUND")
	e.fond:SetAllPoints()
	e.fond:SetColorTexture(1, 1, 1, 0.08)
	local survol = e.cadre:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints()
	survol:SetColorTexture(1, 1, 1, 0.06)
	e.texte = e.cadre:CreateFontString(nil, "OVERLAY", POLICES.famille)
	e.texte:SetPoint("LEFT", 4, 0)
	e.texte:SetJustifyH("LEFT")
	e.texte:SetWordWrap(false)
	-- Un clic sur le titre replie ou déplie la famille (gardé dans ZantDB.carte.replis).
	e.cadre:SetScript("OnClick", function()
		if not e.famille then return end
		A.Replier(e.famille.id)
		rafraichir()
	end)
	entetes[#entetes + 1] = e
	return e
end

-- Le logo d'une colonne d'addon, posé dans l'en-tête au-dessus de ses cases.
local function logoDEntete(e, i)
	local l = e.logos[i]
	if not l then
		l = { image = e.cadre:CreateTexture(nil, "ARTWORK"), ecrit = e.cadre:CreateFontString(nil, "OVERLAY", POLICES.discret) }
		l.image:SetSize(16, 16)
		e.logos[i] = l
	end
	return l
end

-- Le centre de la case n° k (sur n) dans une rangée large de `largeur`, compté depuis sa gauche.
local function centreDeCase(largeur, k, n)
	return largeur - 4 - (n - k) * LARGEUR_CASE - LARGEUR_CASE / 2
end

local function remplirEntete(e, place, largeurColonne)
	local famille = place.famille
	e.famille = famille
	e.texte:SetText((famille.replie and "+ " or "- ") .. famille.nom)
	local utilises = 0
	for colonne = 0, place.colonnes - 1 do
		for k, id in ipairs(famille.colonnes) do
			utilises = utilises + 1
			local l = logoDEntete(e, utilises)
			local x = colonne * largeurColonne + centreDeCase(largeurColonne - 6, k, #famille.colonnes)
			local image = logo(id)
			l.image:ClearAllPoints()
			l.ecrit:ClearAllPoints()
			l.image:SetPoint("CENTER", e.cadre, "LEFT", x, 0)
			l.ecrit:SetPoint("CENTER", e.cadre, "LEFT", x, 0)
			if image then l.image:SetTexture(image) end
			l.image:SetShown(image ~= nil)
			l.ecrit:SetShown(image == nil)
			l.ecrit:SetText(C.NOMS_COLONNES[id])
		end
	end
	for i = utilises + 1, #e.logos do
		e.logos[i].image:Hide()
		e.logos[i].ecrit:Hide()
	end
end

---------------------------------------------------------------------------
-- Les rangées : une chose qu'on voit, son icône, et une case par addon
---------------------------------------------------------------------------
local function creerCase(r)
	local c = {}
	local function clic()
		if not c.source then return end
		local _, message = A.Cliquer(c.source)
		apresClic(message)
	end
	c.interrupteur, c.commun = creerInterrupteur(r.cadre, clic)
	-- Pour une ligne qui se règle chez l'addon : le bouton qui ouvre ses options.
	c.options = petitBouton(r.cadre, "...", 26, clic)
	-- Réglage illisible : un point d'interrogation, rien à cliquer.
	c.inconnu = r.cadre:CreateFontString(nil, "OVERLAY", POLICES.discret)
	c.inconnu:SetText("?")
	-- Affiché chez l'addon mais coupé par un de ses interrupteurs généraux : souligné d'orange.
	c.marque = r.cadre:CreateTexture(nil, "OVERLAY")
	c.marque:SetSize(30, 2)
	c.marque:SetColorTexture(1, 0.67, 0, 1)
	survoler(c.interrupteur, r)
	survoler(c.options, r)
	r.cases[#r.cases + 1] = c
	return c
end

local function creerRangee()
	local r = { cases = {}, presentations = {} }
	r.cadre = CreateFrame("Frame", nil, liste.cadre)
	r.cadre:SetHeight(MESURES.rangee - 1)
	r.cadre:EnableMouse(true)
	r.icone = r.cadre:CreateTexture(nil, "ARTWORK")
	r.icone:SetSize(COTE_ICONE, COTE_ICONE)
	r.icone:SetPoint("LEFT", 2, 0)
	r.nom = r.cadre:CreateFontString(nil, "OVERLAY", POLICES.rangee)
	r.nom:SetPoint("LEFT", DEBUT_NOM, 0)
	r.nom:SetJustifyH("LEFT")
	r.nom:SetWordWrap(false)
	survoler(r.cadre, r)
	rangees[#rangees + 1] = r
	return r
end

local function remplirCase(c, r, element, coupes, x)
	local source = element.source
	local etat, _, remarque = A.Etat(source)
	local controle, pret = A.Controle(source, etat)
	-- Affichée chez l'addon, mais un de ses interrupteurs généraux la cache : on le dit.
	local maitre = coupes[source.id]
	local coupee = etat == "affiche" and maitre ~= nil
	if coupee then remarque = "ne se voit pas : « " .. maitre.clair .. " » est caché" end
	local p = C.Presenter(source, etat, controle, pret, element, remarque, ns.Actif("carte"))
	local connu = etat == "affiche" or etat == "masque"
	c.source, c.p, c.controle, c.etat, c.coupee = source, p, controle, etat, coupee
	c.pret = pret and (controle == "interrupteur" or controle == "options")
	r.presentations[source.id] = p

	for _, cadre in ipairs({ c.interrupteur, c.options, c.inconnu, c.marque }) do cadre:ClearAllPoints() end
	c.interrupteur:SetPoint("CENTER", r.cadre, "LEFT", x, 0)
	c.options:SetPoint("CENTER", r.cadre, "LEFT", x, 0)
	c.inconnu:SetPoint("CENTER", r.cadre, "LEFT", x, 0)
	c.marque:SetPoint("TOP", c.interrupteur, "BOTTOM", 0, -1)
	if controle == "options" then
		c.bouton = c.options
		c.options:Activer(pret)
	else
		c.bouton = c.interrupteur
		c.interrupteur:Regler(etat == "affiche")
		c.interrupteur:Activer(controle == "interrupteur" and pret and connu)
	end
	c.options:SetShown(controle == "options")
	c.interrupteur:SetShown(controle ~= "options" and connu)
	c.inconnu:SetShown(controle ~= "options" and not connu)
	c.marque:SetShown(coupee and controle ~= "options")
	page.cases[source.id] = c
end

local function remplirRangee(r, place, coupes)
	local rangee, famille = place.objet, place.famille
	r.rangee, r.groupe = rangee, rangee.groupe
	vider(r.presentations)
	r.iconeChoisie = poserIcone(r.icone, rangee.icone)
	local largeur = place.largeur - 6
	local utilisees = 0
	for k, colonne in ipairs(famille.colonnes) do
		local element = rangee.cases[colonne]
		if element then
			utilisees = utilisees + 1
			remplirCase(r.cases[utilisees] or creerCase(r), r, element, coupes, centreDeCase(largeur, k, #famille.colonnes))
		end
	end
	for i = utilisees + 1, #r.cases do
		local c = r.cases[i]
		c.source = nil
		c.interrupteur:Hide()
		c.options:Hide()
		c.inconnu:Hide()
		c.marque:Hide()
	end
	-- Le nom : orange quand deux addons montrent franchement la même chose.
	r.largeurNom = math.max(40, largeur - DEBUT_NOM - 4 - #famille.colonnes * LARGEUR_CASE)
	r.nom:SetWidth(r.largeurNom)
	if rangee.statut == "complet" then
		r.nom:SetText("|cffffaa00" .. rangee.nom .. "|r")
	else
		r.nom:SetText(rangee.nom)
	end
end

---------------------------------------------------------------------------
-- Les tuiles à crans : logo de l'addon, nom du réglage, - valeur +
---------------------------------------------------------------------------
local function creerTuile()
	local t = {}
	t.cadre = CreateFrame("Frame", nil, liste.cadre)
	t.cadre:SetHeight(MESURES.rangee - 1)
	t.cadre:EnableMouse(true)
	t.logo = t.cadre:CreateTexture(nil, "ARTWORK")
	t.logo:SetSize(COTE_ICONE, COTE_ICONE)
	t.logo:SetPoint("LEFT", 2, 0)
	t.nom = t.cadre:CreateFontString(nil, "OVERLAY", POLICES.rangee)
	t.nom:SetJustifyH("LEFT")
	t.nom:SetWordWrap(false)
	local function clic(sens)
		if not t.cran then return end
		local _, message = A.Cranter(t.cran, sens)
		apresClic(message)
	end
	t.plus = petitBouton(t.cadre, "+", COTE_BOUTON, function() clic(1) end)
	t.plus:SetPoint("RIGHT", -4, 0)
	t.valeur = t.cadre:CreateFontString(nil, "OVERLAY", POLICES.rangee)
	t.valeur:SetWidth(LARGEUR_VALEUR)
	t.valeur:SetJustifyH("CENTER")
	t.valeur:SetPoint("RIGHT", t.plus, "LEFT", 0, 0)
	t.moins = petitBouton(t.cadre, "-", COTE_BOUTON, function() clic(-1) end)
	t.moins:SetPoint("RIGHT", t.valeur, "LEFT", 0, 0)
	survoler(t.cadre, t)
	survoler(t.plus, t)
	survoler(t.moins, t)
	tuiles[#tuiles + 1] = t
	return t
end

-- Le nom affiché pour un cran. Sans logo, le nom de l'addon est écrit devant : deux addons ont un
-- réglage « Taille des icônes ». La disposition s'en sert pour compter la place qu'il faut.
function MESURES.nomDeCran(cran)
	if logo(cran.addon) then return cran.clair end
	return cran.nom .. " : " .. cran.clair
end

local function remplirTuile(t, place)
	local cran = place.objet
	local etat, valeur = A.EtatCran(cran)
	local pret = A.CranPret(cran, etat)
	t.cran, t.etat, t.pret, t.nombre = cran, etat, pret, valeur
	local image = logo(cran.addon)
	t.logo:SetShown(image ~= nil)
	if image then t.logo:SetTexture(image) end
	t.nom:ClearAllPoints()
	t.nom:SetPoint("LEFT", image and DEBUT_NOM or 4, 0)
	t.largeurNom = math.max(40, place.largeur - 6 - (image and (DEBUT_NOM + 4) or 8) - MESURES.cran)
	t.nom:SetWidth(t.largeurNom)
	local nom = MESURES.nomDeCran(cran)
	t.nomAffiche = nom
	if pret then
		t.nom:SetText(nom)
		t.valeur:SetTextColor(1, 0.82, 0)
	else
		t.nom:SetText("|cffa6a6a6" .. nom .. "|r")
		t.valeur:SetTextColor(0.55, 0.55, 0.55)
	end
	t.texte = etat == "ok" and C.TexteCran(cran, valeur) or "?"
	t.valeur:SetText(t.texte)
	t.moinsPret = pret and C.CranSuivant(cran, valeur, -1) ~= nil
	t.plusPret = pret and C.CranSuivant(cran, valeur, 1) ~= nil
	t.moins:Activer(t.moinsPret)
	t.plus:Activer(t.plusPret)
	page.crans[cran.id] = t
end

local function creerNote()
	local n = liste.cadre:CreateFontString(nil, "OVERLAY", POLICES.discret)
	n:SetJustifyH("LEFT")
	n:SetWordWrap(false)
	notes[#notes + 1] = n
	return n
end

-- Le fin trait vertical entre deux colonnes d'une famille : un pixel d'écran, quelle que soit
-- l'échelle de l'interface (PixelUtil.SetWidth, Blizzard_SharedXML/PixelUtil.lua:39 ; cherchée
-- par son chemin : absente, on pose une largeur de 1).
local function creerTrait()
	local t = liste.cadre:CreateTexture(nil, "BACKGROUND")
	t:SetColorTexture(TRAIT[1], TRAIT[2], TRAIT[3], TRAIT[4])
	local regler = S.Suivre(_G, { "PixelUtil", "SetWidth" })
	if type(regler) == "function" then regler(t, 1, 1) else t:SetWidth(1) end
	traits[#traits + 1] = t
	return t
end

---------------------------------------------------------------------------
-- La page
---------------------------------------------------------------------------

-- La légende des colonnes : le logo de chaque addon et son nom.
local function texteLegende(grille)
	local vues, morceaux = {}, {}
	for _, famille in ipairs(grille.familles) do
		for _, colonne in ipairs(famille.colonnes) do vues[colonne] = true end
	end
	for _, colonne in ipairs(C.COLONNES) do
		if vues[colonne] then
			local image = logo(colonne)
			if colonne == "autre" then
				morceaux[#morceaux + 1] = "Autre : le jeu ou un autre addon"
			else
				morceaux[#morceaux + 1] = (image and ("|T" .. image .. ":14:14|t ") or "") .. C.NOMS_COLONNES[colonne]
			end
		end
	end
	return table.concat(morceaux, "    ")
end

rafraichir = function()
	if not cadrePage then return end
	-- Ce qui se voit réellement sur cet onglet (interrupteurs généraux compris) : c'est là-dessus
	-- que les doublons sont comptés.
	local etats, coupes = C.Effectifs(A.Etats(), onglet)
	local largeur, hauteur = taille()
	local largeurListe = math.max(200, largeur - LARGEUR_BARRE)
	local grille = C.Grille(onglet, etats, A.EtatsCrans(), A.Replis())
	local places, total = C.DisposerGrille(grille, largeurListe, MESURES)
	liste.contenu, liste.vue = total, math.max(MESURES.rangee, hauteur - HAUT - BAS)
	liste.zone:SetSize(largeurListe, liste.vue)
	liste.cadre:SetSize(largeurListe, math.max(1, total))

	vider(page.cases)
	vider(page.crans)
	vider(page.familles)
	vider(page.visibles)
	vider(page.textes)
	vider(page.traits)
	page.places, page.largeurListe = places, largeurListe
	local nombre = { famille = 0, rangee = 0, cran = 0, note = 0, trait = 0 }
	for _, place in ipairs(places) do
		nombre[place.sorte] = nombre[place.sorte] + 1
		local i = nombre[place.sorte]
		if place.sorte == "famille" then
			local e = entetes[i] or creerEntete()
			e.cadre:ClearAllPoints()
			e.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", place.x, -place.y - 1)
			e.cadre:SetWidth(place.largeur)
			remplirEntete(e, place, place.largeurColonne)
			e.cadre:Show()
			page.familles[place.famille.id] = e
		elseif place.sorte == "rangee" then
			local r = rangees[i] or creerRangee()
			r.cadre:ClearAllPoints()
			r.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", place.x, -place.y)
			r.cadre:SetWidth(place.largeur - 6)
			remplirRangee(r, place, coupes)
			r.cadre:Show()
			page.visibles[#page.visibles + 1] = r
		elseif place.sorte == "cran" then
			local t = tuiles[i] or creerTuile()
			t.cadre:ClearAllPoints()
			t.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", place.x, -place.y)
			t.cadre:SetWidth(place.largeur - 6)
			remplirTuile(t, place)
			t.cadre:Show()
		elseif place.sorte == "trait" then
			-- Un peu plus court que les rangées : il ne touche pas le titre de la famille suivante.
			local t = traits[i] or creerTrait()
			t:ClearAllPoints()
			t:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", place.x, -place.y - 2)
			t:SetHeight(place.hauteur - 5)
			t:Show()
			page.traits[#page.traits + 1] = { famille = place.famille.id, x = place.x, y = place.y, hauteur = place.hauteur, texture = t }
		else
			local n = notes[i] or creerNote()
			n:ClearAllPoints()
			n:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", place.x + 4, -place.y - 2)
			n:SetWidth(place.largeur - 8)
			n:SetText(place.objet)
			n:Show()
			page.textes[#page.textes + 1] = place.objet
		end
	end
	for i = nombre.famille + 1, #entetes do
		entetes[i].famille = nil
		entetes[i].cadre:Hide()
	end
	for i = nombre.rangee + 1, #rangees do
		rangees[i].rangee = nil
		rangees[i].cadre:Hide()
	end
	for i = nombre.cran + 1, #tuiles do
		tuiles[i].cran = nil
		tuiles[i].cadre:Hide()
	end
	for i = nombre.note + 1, #notes do notes[i]:Hide() end
	for i = nombre.trait + 1, #traits do traits[i]:Hide() end
	defiler(liste.position) -- la position est gardée (bornée) : un clic ne fait pas remonter la grille

	for _, definition in ipairs(ONGLETS) do
		local bouton = boutonsOnglets[definition.id]
		if definition.id == onglet then
			bouton:LockHighlight()
			accroche:SetText(definition.accroche)
		else
			bouton:UnlockHighlight()
		end
	end
	accroche:SetWidth(largeur - 8)
	legende:SetText(texteLegende(grille))
	texteMessage:SetWidth(math.max(100, largeur - 12))
	local changements = #A.Historique()
	annuler:SetText("Annuler mes changements (" .. changements .. ")")
	annuler:SetEnabled(changements > 0)
end
page.rafraichir = rafraichir

local function creer(cadre)
	cadrePage = cadre

	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Carte et minimap")

	local gauche
	for _, definition in ipairs(ONGLETS) do
		local bouton = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
		bouton:SetSize(130, 22)
		if gauche then
			bouton:SetPoint("LEFT", gauche, "RIGHT", 6, 0)
		else
			bouton:SetPoint("TOPLEFT", 4, -28)
		end
		bouton:SetText(definition.titre)
		bouton:SetScript("OnClick", function()
			-- Changer d'onglet ramène en haut ; recliquer le même onglet aussi.
			onglet, liste.position = definition.id, 0
			rafraichir()
		end)
		boutonsOnglets[definition.id] = bouton
		gauche = bouton
	end

	annuler = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	annuler:SetSize(220, 22)
	annuler:SetPoint("LEFT", gauche, "RIGHT", 18, 0)
	annuler:SetScript("OnClick", function()
		local _, message = A.Annuler()
		apresClic(message)
	end)

	-- À droite des boutons : quel logo est quel addon.
	legende = cadre:CreateFontString(nil, "OVERLAY", POLICES.aide)
	legende:SetPoint("LEFT", annuler, "RIGHT", 14, 0)
	legende:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	legende:SetJustifyH("LEFT")
	legende:SetWordWrap(false)
	legende:SetTextColor(0.75, 0.75, 0.75)

	accroche = cadre:CreateFontString(nil, "OVERLAY", POLICES.aide)
	accroche:SetPoint("TOPLEFT", 4, -56)
	accroche:SetJustifyH("LEFT")
	accroche:SetJustifyV("TOP")
	accroche:SetMaxLines(1)
	accroche:SetTextColor(0.75, 0.75, 0.75)

	texteMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMessage:SetPoint("BOTTOMLEFT", cadre, "BOTTOMLEFT", 4, 6)
	texteMessage:SetJustifyH("LEFT")
	texteMessage:SetWordWrap(false)
	texteMessage:SetTextColor(1, 0.82, 0)

	creerListe(cadre)

	page.annuler, page.message, page.accroche, page.legende = annuler, texteMessage, accroche, legende
end

ns.Page({ id = "carte", titre = "Carte et minimap", ordre = 655, icone = ICONE, creer = creer, afficher = rafraichir })
