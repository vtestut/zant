-- zant, page « Boutons de minimap ». En haut, les réglages du tiroir : deux interrupteurs
-- (vert « Oui », rouge « Non »), le sens d'ouverture et le fond (un sélecteur chacun), les colonnes. En dessous, une liste
-- simple qui défile à la molette : l'icône de l'addon, son nom, et un interrupteur « Dans le
-- tiroir » (oui = rangé, non = laissé sur la minimap). Rien ne ressemble à un bouton s'il ne fait
-- rien : une ligne qu'on ne peut pas ranger porte un simple texte. L'origine d'une ligne (LibDBIcon,
-- menu du jeu…) n'est dite que dans son infobulle. Aucune dimension de fenêtre en dur : la place
-- vient de la taille réelle de la page. Ce qui est listé et le défilement : MinimapRegles.lua.
local _, ns = ...

local R = ns.MinimapRegles
local M = ns.Minimap

local MARGE = 4
local Y_DETECTION, Y_MENU, Y_RANGEE = -36, -64, -96 -- les deux interrupteurs, puis la rangée de boutons
local PAS_RANGEE, ESPACE = 30, 12                   -- hauteur d'une rangée de réglages, écart entre deux
local HAUTEUR_ENTETE = 24                           -- la phrase au-dessus de la liste
local HAUTEUR_LIGNE = 30
local PAS_MOLETTE = HAUTEUR_LIGNE                   -- un cran de molette : une ligne
local LARGEUR_INTER, HAUTEUR_INTER = 74, 22
local LARGEUR_LIBELLE, LARGEUR_SENS, LARGEUR_FOND = 128, 420, 210 -- un libellé, puis son sélecteur
local LARGEUR_BARRE = 22                            -- barre de défilement, à droite de la liste
local BAS = 24                                      -- la ligne d'aide du bas
-- Le curseur des barres de défilement du jeu (Blizzard_SharedXML/HybridScrollFrame.xml:43-46).
local CURSEUR = "Interface\\Buttons\\UI-ScrollBar-Knob"

local cadrePage
local lignes = {}  -- cadres de ligne réutilisés, créés à la demande
local rangee = {}  -- les réglages en boutons, placés de gauche à droite : { cadre = , largeur = }
local liste = { position = 0, maximum = 0, contenu = 0, vue = 0 } -- zone, cadre (contenu), barre
local interDetection, interMenu, texteMenu
local texteEtat, texteColonnes, texteEntete, texteVide, choixSens, choixFond

-- Accès pour les essais à blanc.
ns.pageMinimap = { lignes = lignes, liste = liste }

local rafraichir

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

---------------------------------------------------------------------------
-- L'interrupteur : celui de toutes les pages (ns.Style.Interrupteur, Fenetre.lua). Vert « Oui »,
-- rouge « Non ». Il ne change pas tout seul : la page relit le réglage puis le règle.
---------------------------------------------------------------------------
local function creerInterrupteur(parent, surClic)
	return ns.Style.Interrupteur(parent, { largeur = LARGEUR_INTER, hauteur = HAUTEUR_INTER, surClic = surClic })
end

---------------------------------------------------------------------------
-- Défilement : un ScrollFrame simple, la molette, et un curseur (Slider) à droite, comme dans
-- PageSources.lua. SetScrollChild et SetVerticalScroll : SimpleScrollFrameAPIDocumentation.lua:91
-- et 103 ; EnableMouseWheel : SimpleScriptRegionAPIDocumentation.lua:95 ; Slider :
-- SimpleSliderAPIDocumentation.lua:79-195.
---------------------------------------------------------------------------
local enReglage = false -- vrai pendant qu'on pose nous-mêmes la valeur du curseur

local function defiler(position)
	liste.position, liste.maximum = R.Borner(position, liste.contenu, liste.vue)
	liste.zone:SetVerticalScroll(liste.position)
	enReglage = true
	liste.barre:SetMinMaxValues(0, liste.maximum)
	liste.barre:SetValue(liste.position)
	enReglage = false
	if liste.maximum > 0 then liste.barre:Show() else liste.barre:Hide() end
end

local function creerListe(cadre)
	liste.zone = CreateFrame("ScrollFrame", nil, cadre)
	liste.cadre = CreateFrame("Frame", nil, liste.zone)
	liste.cadre:SetSize(1, 1)
	liste.zone:SetScrollChild(liste.cadre)
	liste.zone:EnableMouseWheel(true)
	-- sens : 1 molette vers le haut, -1 vers le bas.
	liste.molette = function(_, sens)
		sens = lisible(sens, "number")
		if sens then defiler(liste.position - sens * PAS_MOLETTE) end
	end
	liste.zone:SetScript("OnMouseWheel", liste.molette)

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
-- Les lignes de la liste
---------------------------------------------------------------------------
local function creerLigne()
	local l = {}
	l.cadre = CreateFrame("Frame", nil, liste.cadre)
	l.cadre:SetHeight(HAUTEUR_LIGNE - 2)
	-- Une ligne sur deux est légèrement éclaircie, pour suivre la ligne de l'œil.
	l.fond = l.cadre:CreateTexture(nil, "BACKGROUND")
	l.fond:SetAllPoints()
	l.fond:SetColorTexture(1, 1, 1, 0.05)

	l.inter = creerInterrupteur(l.cadre, function()
		if l.id then M.Basculer(l.id) end
		rafraichir()
	end)
	l.inter:SetPoint("LEFT", 4, 0)
	l.bouton = l.inter -- pour les essais

	-- Pour une ligne sans interrupteur : son état, en simple texte.
	l.etat = l.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	l.etat:SetPoint("LEFT", 8, 0)
	l.etat:SetTextColor(1, 0.67, 0)

	l.icone = l.cadre:CreateTexture(nil, "ARTWORK")
	l.icone:SetSize(20, 20)
	l.icone:SetPoint("LEFT", LARGEUR_INTER + 16, 0)

	l.nom = l.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	l.nom:SetPoint("LEFT", l.icone, "RIGHT", 8, 0)
	l.nom:SetJustifyH("LEFT")

	l.note = l.cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	l.note:SetPoint("LEFT", l.nom, "RIGHT", 12, 0)
	l.note:SetJustifyH("LEFT")

	-- L'origine et le détail de la ligne : seulement dans l'infobulle du jeu, au survol
	-- (GameTooltip, Blizzard_GameTooltip/Mainline/GameTooltip.xml:249).
	l.cadre:EnableMouse(true)
	l.cadre:SetScript("OnEnter", function(self)
		local bulle = ns.Resoudre("GameTooltip")
		if type(bulle) ~= "table" or not l.entree then return end
		bulle:SetOwner(self, "ANCHOR_CURSOR")
		bulle:SetText(l.entree.nom)
		for _, detail in ipairs(R.Details(l.entree)) do bulle:AddLine(detail, 0.8, 0.8, 0.8, true) end
		bulle:Show()
	end)
	l.cadre:SetScript("OnLeave", function()
		local bulle = ns.Resoudre("GameTooltip")
		if type(bulle) == "table" then bulle:Hide() end
	end)
	-- La molette fait défiler la liste même quand la souris est sur une ligne ou sur son interrupteur.
	l.cadre:EnableMouseWheel(true)
	l.cadre:SetScript("OnMouseWheel", liste.molette)
	l.inter:EnableMouseWheel(true)
	l.inter:SetScript("OnMouseWheel", liste.molette)

	lignes[#lignes + 1] = l
	return l
end

local function remplirLigne(l, ligne, rang)
	l.id, l.entree, l.bascule = ligne.id, ligne.entree, ligne.bascule
	if rang % 2 == 0 then l.fond:Show() else l.fond:Hide() end
	if ligne.bascule then
		l.inter:Regler(ligne.oui == true)
		l.inter:Show()
		l.etat:Hide()
	else
		l.inter:Hide()
		l.etat:SetText("Impossible")
		l.etat:Show()
	end
	l.iconePosee = M.PoserIcone(l.icone, ligne.entree)
	l.nom:SetText(ligne.nom)
	l.note:SetText(ligne.note or "")
end

---------------------------------------------------------------------------
-- La page
---------------------------------------------------------------------------
-- Place les réglages en boutons de gauche à droite, en passant à la rangée suivante quand la page
-- est trop étroite. Renvoie la hauteur (négative) sous la dernière rangée.
local function rangerReglages(largeur)
	local x, y = MARGE, Y_RANGEE
	for _, element in ipairs(rangee) do
		if x > MARGE and x + element.largeur > largeur then x, y = MARGE, y - PAS_RANGEE end
		element.cadre:ClearAllPoints()
		element.cadre:SetPoint("TOPLEFT", cadrePage, "TOPLEFT", x, y)
		x = x + element.largeur + ESPACE
	end
	return y - PAS_RANGEE
end

-- Un réglage à plusieurs positions : son libellé, puis le sélecteur commun (ns.Style.Selecteur),
-- dans un petit cadre qui se place d'un bloc. Renvoie le cadre et le sélecteur.
local function creerChoix(cadre, libelle, largeur, choix, surChoix)
	local bloc = CreateFrame("Frame", nil, cadre)
	bloc:SetSize(LARGEUR_LIBELLE + largeur, 24)
	local texte = bloc:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texte:SetPoint("LEFT", 0, 0)
	texte:SetWidth(LARGEUR_LIBELLE - 6)
	texte:SetJustifyH("LEFT")
	texte:SetText(libelle)
	local selecteur = ns.Style.Selecteur(bloc, { choix = choix, largeur = largeur, hauteur = 24, surChoix = surChoix })
	selecteur:SetPoint("LEFT", LARGEUR_LIBELLE, 0)
	return bloc, selecteur
end

rafraichir = function()
	if not cadrePage then return end
	local reglages = M.Reglages()
	local actif = ns.Actif("minimap")
	local largeur, hauteur = taille()

	-- Les réglages.
	interDetection:Regler(reglages.detection == true)
	if not M.CompartimentPresent() then
		interMenu:Hide()
		texteMenu:SetText("Menu « Add-ons » du jeu : absent de ce client.")
	elseif not M.MenuLisible() then
		interMenu:Hide()
		texteMenu:SetText("Menu « Add-ons » du jeu : illisible, laissé tel quel.")
	else
		interMenu:Regler(reglages.menuDansTiroir == true)
		interMenu:Show()
		texteMenu:SetText("Mettre aussi dans le tiroir le menu « Add-ons » du jeu (son bouton est alors caché)")
	end
	choixSens:Regler(R.Sens(reglages.sens))
	choixFond:Regler(R.Opacite(reglages.opacite))
	texteColonnes:SetText("Colonnes : " .. R.Colonnes(reglages.colonnes))
	local y = rangerReglages(largeur)

	-- La liste : rien tant que le module est arrêté (aucun bouton n'est rangé).
	local lignesPage, caches = {}, 0
	if actif then lignesPage, caches = R.LignesPage(M.Liste()) end
	if actif then
		texteEtat:SetText(R.Resume(M.NombreRanges(), caches))
	else
		texteEtat:SetText("")
	end
	texteEntete:ClearAllPoints()
	texteEntete:SetPoint("TOPLEFT", cadrePage, "TOPLEFT", MARGE, y - 4)
	if not actif then
		texteEntete:SetText("")
		texteVide:SetText("|cffffaa00Le module est désactivé : aucun bouton n'est rangé. Active-le dans la page « Réglages et santé ».|r")
	elseif #lignesPage == 0 then
		texteEntete:SetText("")
		texteVide:SetText("Aucun bouton connu pour l'instant.")
	else
		texteEntete:SetText("|cffffd100Dans le tiroir ?|r  Oui : rangé dans le tiroir.  Non : laissé sur la minimap.")
		texteVide:SetText("")
	end

	local haut = -y + HAUTEUR_ENTETE
	local largeurListe = math.max(200, largeur - LARGEUR_BARRE - MARGE)
	liste.contenu, liste.vue = #lignesPage * HAUTEUR_LIGNE, math.max(HAUTEUR_LIGNE, hauteur - haut - BAS)
	liste.zone:ClearAllPoints()
	liste.zone:SetPoint("TOPLEFT", cadrePage, "TOPLEFT", 0, -haut)
	liste.zone:SetSize(largeurListe, liste.vue)
	liste.cadre:SetSize(largeurListe, math.max(1, liste.contenu))
	texteVide:ClearAllPoints()
	texteVide:SetPoint("TOPLEFT", cadrePage, "TOPLEFT", MARGE, -haut - 4)
	texteVide:SetWidth(largeurListe)

	for i, ligne in ipairs(lignesPage) do
		local l = lignes[i] or creerLigne()
		l.cadre:ClearAllPoints()
		l.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -(i - 1) * HAUTEUR_LIGNE)
		l.cadre:SetWidth(largeurListe)
		remplirLigne(l, ligne, i)
		l.cadre:Show()
	end
	for i = #lignesPage + 1, #lignes do
		lignes[i].id, lignes[i].entree = nil, nil
		lignes[i].cadre:Hide()
	end
	defiler(liste.position) -- la position est gardée (bornée) : un clic ne fait pas remonter la liste
end
ns.pageMinimap.rafraichir = rafraichir

local function creer(cadre)
	cadrePage = cadre

	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", MARGE, -4)
	titre:SetText("Boutons de minimap")

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEtat:SetPoint("LEFT", titre, "RIGHT", 16, 0)

	-- Les deux options à deux états : un interrupteur, puis ce qu'il fait, en clair.
	interDetection = creerInterrupteur(cadre, function()
		M.ReglerDetection(not M.Reglages().detection)
		rafraichir()
	end)
	interDetection:SetPoint("TOPLEFT", MARGE, Y_DETECTION)
	local texteDetection = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteDetection:SetPoint("LEFT", interDetection, "RIGHT", 10, 0)
	texteDetection:SetText("Trouver tout seul les boutons que les addons posent sur la minimap")

	interMenu = creerInterrupteur(cadre, function()
		if not M.CompartimentPresent() or not M.MenuLisible() then return end
		M.MenuDansTiroir(not M.Reglages().menuDansTiroir)
		if not ns.Actif("minimap") then
			ns.Dire("boutons de minimap : réglage noté ; il s'appliquera quand le module sera activé (page « Réglages et santé »).")
		end
		rafraichir()
	end)
	interMenu:SetPoint("TOPLEFT", MARGE, Y_MENU)
	texteMenu = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMenu:SetPoint("LEFT", cadre, "TOPLEFT", MARGE + LARGEUR_INTER + 10, Y_MENU - HAUTEUR_INTER / 2)

	-- Sens d'ouverture : les cinq choix côte à côte (automatique, bas, haut, gauche, droite).
	local sens = {}
	for i, valeur in ipairs(R.SENS) do sens[i] = { valeur = valeur, texte = R.NOMS_SENS[valeur] } end
	local blocSens
	blocSens, choixSens = creerChoix(cadre, "Le tiroir s'ouvre :", LARGEUR_SENS, sens, function(valeur)
		M.ReglerSens(valeur)
		rafraichir()
	end)

	-- Fond du tiroir : les trois crans côte à côte (léger, sombre, plein).
	local fonds = {}
	for cran, nom in ipairs(R.NOMS_OPACITE) do fonds[cran] = { valeur = cran, texte = nom } end
	local blocFond
	blocFond, choixFond = creerChoix(cadre, "Fond du tiroir :", LARGEUR_FOND, fonds, function(valeur)
		M.ReglerOpacite(valeur)
		rafraichir()
	end)

	-- Colonnes : le nombre, puis « - » et « + », dans un petit cadre qui se place d'un bloc.
	local colonnes = CreateFrame("Frame", nil, cadre)
	colonnes:SetSize(166, 24)
	texteColonnes = colonnes:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texteColonnes:SetPoint("LEFT", 0, 0)
	texteColonnes:SetWidth(100)
	texteColonnes:SetJustifyH("LEFT")
	local moins = CreateFrame("Button", nil, colonnes, "UIPanelButtonTemplate")
	moins:SetSize(28, 24)
	moins:SetPoint("LEFT", 102, 0)
	moins:SetText("-")
	moins:SetScript("OnClick", function()
		M.ReglerColonnes(R.Colonnes(M.Reglages().colonnes) - 1)
		rafraichir()
	end)
	local plus = CreateFrame("Button", nil, colonnes, "UIPanelButtonTemplate")
	plus:SetSize(28, 24)
	plus:SetPoint("LEFT", moins, "RIGHT", 4, 0)
	plus:SetText("+")
	plus:SetScript("OnClick", function()
		M.ReglerColonnes(R.Colonnes(M.Reglages().colonnes) + 1)
		rafraichir()
	end)

	local tiroir = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	tiroir:SetSize(190, 24)
	tiroir:SetText("Ouvrir ou fermer le tiroir")
	tiroir:SetScript("OnClick", function()
		M.BasculerTiroir()
		rafraichir()
	end)

	rangee[1] = { cadre = blocSens, largeur = LARGEUR_LIBELLE + LARGEUR_SENS }
	rangee[2] = { cadre = blocFond, largeur = LARGEUR_LIBELLE + LARGEUR_FOND }
	rangee[3] = { cadre = colonnes, largeur = 166 }
	rangee[4] = { cadre = tiroir, largeur = 190 }

	texteEntete = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEntete:SetJustifyH("LEFT")

	creerListe(cadre)

	texteVide = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteVide:SetJustifyH("LEFT")

	local aide = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("BOTTOMLEFT", cadre, "BOTTOMLEFT", MARGE, 4)
	aide:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	aide:SetJustifyH("LEFT")
	aide:SetWordWrap(false)
	aide:SetText("Un bouton manque dans la liste ? Écris /zant minimap ajouter NomDuCadre (le nom se lit avec /fstack, la souris sur le bouton).")

	local p = ns.pageMinimap
	p.detection, p.menu, p.texteMenu = interDetection, interMenu, texteMenu
	p.sens, p.fond, p.moins, p.plus, p.tiroir = choixSens, choixFond, moins, plus, tiroir
	p.etat, p.entete, p.vide = texteEtat, texteEntete, texteVide
end

-- Un bouton créé plus tard, ou rendu à la fin d'un combat : la page se met à jour si elle est affichée.
M.SurChangement = function()
	local page, fenetre = ns.PageCourante(), ns.Fenetre()
	if page and page.id == "minimap" and fenetre and fenetre:IsShown() then rafraichir() end
end

ns.Page({ id = "minimap", titre = "Boutons de minimap", ordre = 600, creer = creer, afficher = rafraichir })
