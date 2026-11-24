-- zant, page « Options des addons » : à gauche, la liste de tous les addons qui ont des options
-- (un panneau dans Échap > Options > onglet AddOns, ou leur propre fenêtre), avec une zone
-- « Chercher un addon » ; à droite, les options de la ligne choisie.
-- Un clic sur une ligne la choisit et montre quelque chose à droite, sans jamais ouvrir de fenêtre :
--   panneau qui appartient à l'addon : il s'affiche à droite (module « options », Oui par défaut),
--     puis il est rendu tel quel dès qu'on quitte la ligne, la page ou la fenêtre ;
--   addon qui a sa propre fenêtre d'options : la droite le dit, avec le bouton « Ouvrir ses options » ;
--   panneau dessiné par le jeu : la droite l'explique, avec le bouton « Ouvrir dans le jeu ».
-- Seuls les boutons ouvrent : « Ouvrir » / « Dans le jeu » sur la ligne, et le gros bouton de droite.
-- En arrivant sur la page, la dernière ligne consultée (ZantDB.options.dernier), sinon la
-- première, est déjà choisie. Toute la logique est dans modules/OptionsAddons.lua ; le tri, le
-- filtre et les textes dans OptionsAddonsRegles.lua. Aucune dimension de fenêtre en dur.
local _, ns = ...

local S = ns.Style
local R = ns.OptionsRegles
local O = ns.OptionsAddons

local MODULE = "options"
local HAUT, BAS = 92, 30                    -- place prise par l'en-tête et par le message du bas
local RECHERCHE = 28                        -- place prise par la zone de recherche, au-dessus de la liste
local HAUTEURS = { ligne = 40, titre = 34, fenetre = 40 }
local LARGEUR_BARRE = 22                    -- barre de défilement, à droite de la liste
local LARGEUR_OUVRIR = 104
local ESPACE = 16
-- La zone que le jeu donne à un canvas, calculée depuis Blizzard_SettingsPanel.xml:5, 58-69
-- (panneau de 920 x 724, liste de 199 à gauche, marges) : environ 665 x 601.
local LARGEUR_CANVAS, HAUTEUR_CANVAS = 665, 601
-- Le curseur des barres de défilement du jeu (Blizzard_SharedXML/HybridScrollFrame.xml:43-46).
local CURSEUR = "Interface\\Buttons\\UI-ScrollBar-Knob"

local ACCROCHE = "Clique sur un addon pour voir ses options à droite. « Ouvrir » affiche sa propre fenêtre ; « Dans le jeu » ouvre les options du jeu sur cet addon (le jeu ferme alors zant)."
local LIBELLE = "Afficher les options ici"
local AIDE_VIDE = "Aucun addon chargé n'a d'options à montrer ici."

local cadrePage
local lignes, titres = {}, {}   -- cadres réutilisés, créés à la demande
local depliees = {}             -- [id de catégorie] = true
local liste, droite = nil, {}   -- droite : zone, titre, aide, action, hote, fond
local interrupteur, accroche, texteMessage, saisie
local recherche = ""            -- le texte de la zone « Chercher un addon »
local choix                     -- la ligne choisie : { cle = , element = }, ou nil
local raison                    -- pourquoi son panneau n'est pas affiché ici alors qu'il le pourrait
local enCours = false           -- un rafraîchissement est en cours
local enChoix = false           -- un clic est en cours : la page se rafraîchit à la fin, une fois
local combatAnnonce = false     -- vrai entre PLAYER_REGEN_DISABLED et PLAYER_REGEN_ENABLED

-- Accès pour les essais à blanc, et la liste défilante partagée avec la page « Raccourcis ».
ns.pageOptions = { lignes = lignes, titres = titres, droite = droite }

local function lisible(valeur, sorte)
	if issecretvalue ~= nil and issecretvalue(valeur) then return nil end
	if type(valeur) ~= sorte then return nil end
	return valeur
end

local function montrer(objet, visible)
	if visible then objet:Show() else objet:Hide() end
end

-- Taille réelle de la page ; tant que le jeu ne l'a pas calculée, on la déduit de ns.FENETRE.
local function taille(cadre)
	local largeur, hauteur = lisible(cadre:GetWidth(), "number"), lisible(cadre:GetHeight(), "number")
	local f = ns.FENETRE
	local marges = f.marges or { gauche = 16, haut = 34, droite = 14, bas = 14 }
	if not largeur or largeur < 1 then largeur = f.largeur - f.barre - marges.gauche - marges.droite end
	if not hauteur or hauteur < 1 then hauteur = f.hauteur - marges.haut - marges.bas end
	return largeur, hauteur
end
ns.pageOptions.Taille = taille

---------------------------------------------------------------------------
-- Liste défilante : un ScrollFrame simple, la molette, et un curseur (Slider) à droite.
-- Même technique que PageSources.lua (Blizzard_SharedXML/SecureScrollTemplates.lua:23-25, 54-62).
---------------------------------------------------------------------------
local function creerListe(cadre, haut, pas)
	local l = { position = 0, maximum = 0, contenu = 0, vue = 0 }
	local enReglage = false
	l.zone = CreateFrame("ScrollFrame", nil, cadre)
	l.zone:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -haut)
	l.cadre = CreateFrame("Frame", nil, l.zone)
	l.cadre:SetSize(1, 1)
	l.zone:SetScrollChild(l.cadre)
	l.zone:EnableMouseWheel(true)

	function l.Defiler(position)
		l.position, l.maximum = R.Borner(position, l.contenu, l.vue)
		l.zone:SetVerticalScroll(l.position)
		enReglage = true
		l.barre:SetMinMaxValues(0, l.maximum)
		l.barre:SetValue(l.position)
		enReglage = false
		montrer(l.barre, l.maximum > 0)
	end

	-- Pose la taille de la zone et celle du contenu, en gardant la position (bornée).
	function l.Regler(largeur, vue, contenu)
		l.vue, l.contenu = vue, contenu
		l.zone:SetSize(largeur, vue)
		l.cadre:SetSize(largeur, math.max(1, contenu))
		l.Defiler(l.position)
	end

	-- sens : 1 molette vers le haut, -1 vers le bas.
	l.zone:SetScript("OnMouseWheel", function(_, sens)
		sens = lisible(sens, "number")
		if sens then l.Defiler(l.position - sens * pas) end
	end)

	local barre = CreateFrame("Slider", nil, cadre)
	barre:SetOrientation("VERTICAL")
	barre:SetWidth(16)
	barre:SetPoint("TOPLEFT", l.zone, "TOPRIGHT", 4, 0)
	barre:SetPoint("BOTTOMLEFT", l.zone, "BOTTOMRIGHT", 4, 0)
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
		if valeur and not enReglage then l.Defiler(valeur) end
	end)
	l.barre = barre
	return l
end
ns.pageOptions.CreerListe = creerListe

---------------------------------------------------------------------------
-- La ligne choisie
---------------------------------------------------------------------------
local rafraichir

local function dire(message)
	if texteMessage then texteMessage:SetText(message or "") end
end

-- La page est-elle réellement à l'écran ?
local function visible()
	local fenetre = ns.Fenetre()
	return cadrePage ~= nil and cadrePage:IsShown() and fenetre ~= nil and fenetre:IsShown() and ns.PageCourante() ~= nil and ns.PageCourante().id == "optionsaddons"
end

local function enCombat()
	return combatAnnonce or InCombatLockdown() == true
end

-- Ce que la page retient d'une séance à l'autre : la clé de la dernière ligne consultée (un nom
-- d'addon, rien de personnel).
local function memoire()
	return ns.Reglages(MODULE, { dernier = "" })
end

local function nomDe(element)
	return element.sorte == "fenetre" and element.nom or element.categorie.nom
end

local function dossierDe(element)
	return element.sorte == "fenetre" and element.dossier or element.categorie.dossier
end

-- « fenetre », « ici » ou « jeu » (R.Mode). Seule la ligne principale d'un addon mène à sa
-- propre fenêtre ; une sous-catégorie reste un panneau, à sa place.
local function modeDe(element)
	local propre = element.sorte == "fenetre" or (element.niveau == 0 and O.Ouverture(dossierDe(element)) ~= nil)
	return R.Mode(element, ns.Actif(MODULE), propre)
end

-- Ouvre les options de cet élément hors de zant : sa propre fenêtre, ou le panneau du jeu.
local function ouvrir(element)
	local reussi, message
	if modeDe(element) == "fenetre" then
		reussi, message = O.OuvrirFenetre(dossierDe(element), nomDe(element))
	else
		reussi, message = O.OuvrirCategorie(element.categorie, false)
	end
	rafraichir()
	dire(message)
	return reussi
end

-- Choisit une ligne. `parClic` : c'est Virgile qui a cliqué (sinon : choix fait en arrivant sur
-- la page). Son panneau s'affiche à droite si c'est possible ; sa propre fenêtre ne s'ouvre jamais
-- d'ici, seulement par un bouton « Ouvrir » (`ouvrir`) ; dans tous les cas la droite dit où sont
-- ses options.
local function choisir(element, parClic)
	if element.sorte == "titre" then return end
	enChoix = true
	choix = { cle = R.Cle(element), element = element }
	raison = nil
	if parClic then memoire().dernier = choix.cle end
	local mode, message = modeDe(element), nil
	if mode == "ici" then
		-- Le cadre hôte est montré d'abord, pour que le panneau arrive dans un cadre visible
		-- comme dans le jeu ; si l'emprunt est refusé, le rafraîchissement le recache.
		droite.hote:Show()
		local reussi, refus = O.Emprunter(element.categorie, droite.hote)
		if reussi then
			message = nomDe(element) .. " : ses options sont affichées à droite."
		else
			raison, message = refus, refus
		end
	else
		O.Rendre("autre ligne choisie")
		if mode == "fenetre" and parClic then
			message = nomDe(element) .. " : il a sa propre fenêtre d'options, clique « Ouvrir » pour l'afficher."
		elseif mode == "jeu" and parClic then
			message = nomDe(element) .. " : ses options s'ouvrent dans le jeu, par le bouton de droite."
		end
	end
	enChoix = false
	rafraichir()
	if parClic then dire(message) end
end

-- En arrivant sur la page (et après un combat, ou quand l'interrupteur change) : la ligne déjà
-- choisie, sinon la dernière consultée, sinon la première, est montrée à droite.
local function afficher()
	if not cadrePage then return end
	local categories, fenetres = O.Categories()
	local cle = choix and choix.cle or memoire().dernier
	local parent = R.ParentDe(categories, cle)
	if parent then depliees[parent] = true end
	local element = R.Choisir(R.Elements(categories, depliees, fenetres), cle)
	if element then
		choisir(element, false)
	else
		choix, raison = nil, nil
		rafraichir()
	end
end

---------------------------------------------------------------------------
-- Lignes
---------------------------------------------------------------------------
local function creerLigne()
	local ligne = {}
	ligne.cadre = CreateFrame("Button", nil, liste.cadre)
	ligne.cadre:SetHeight(HAUTEURS.ligne - 2)
	ligne.selection = ligne.cadre:CreateTexture(nil, "BACKGROUND")
	ligne.selection:SetAllPoints()
	ligne.selection:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.18)
	ligne.cadre:SetHighlightTexture(S.SURBRILLANCE, "ADD")
	ligne.cadre:SetScript("OnClick", function()
		if ligne.element then choisir(ligne.element, true) end
	end)

	-- Le petit bouton qui déplie ou replie les sous-catégories.
	ligne.plier = CreateFrame("Button", nil, ligne.cadre, "UIPanelButtonTemplate")
	ligne.plier:SetSize(22, 20)
	ligne.plier:SetScript("OnClick", function()
		local element = ligne.element
		if not element or element.sorte ~= "ligne" then return end
		local id = element.categorie.id
		depliees[id] = not depliees[id] or nil
		rafraichir()
	end)

	ligne.icone = ligne.cadre:CreateTexture(nil, "ARTWORK")
	ligne.icone:SetSize(20, 20)

	ligne.nom = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ligne.nom:SetJustifyH("LEFT")
	ligne.nom:SetWordWrap(false)
	ligne.precision = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	ligne.precision:SetJustifyH("LEFT")
	ligne.precision:SetWordWrap(false)

	ligne.ouvrir = CreateFrame("Button", nil, ligne.cadre, "UIPanelButtonTemplate")
	ligne.ouvrir:SetSize(LARGEUR_OUVRIR - 6, 22)
	ligne.ouvrir:SetPoint("RIGHT", ligne.cadre, "RIGHT", -2, 0)
	ligne.ouvrir:SetScript("OnClick", function()
		if ligne.element then ouvrir(ligne.element) end
	end)

	lignes[#lignes + 1] = ligne
	return ligne
end

local function creerTitre()
	local titre = {}
	titre.cadre = CreateFrame("Frame", nil, liste.cadre)
	titre.cadre:SetHeight(HAUTEURS.titre - 8)
	titre.fond = titre.cadre:CreateTexture(nil, "BACKGROUND")
	titre.fond:SetAllPoints()
	titre.fond:SetColorTexture(1, 1, 1, 0.07)
	titre.texte = titre.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	titre.texte:SetPoint("LEFT", 6, 0)
	titre.texte:SetPoint("RIGHT", -4, 0)
	titre.texte:SetJustifyH("LEFT")
	titre.texte:SetWordWrap(false)
	titres[#titres + 1] = titre
	return titre
end

local function remplirLigne(ligne, element, largeur, combat)
	ligne.element = element
	local estFenetre = element.sorte == "fenetre"
	local fiche = element.categorie
	local retrait = (element.niveau == 1) and 26 or 0
	local aDesEnfants = not estFenetre and element.niveau == 0 and element.enfants > 0
	local mode = modeDe(element)

	ligne.plier:ClearAllPoints()
	ligne.plier:SetPoint("LEFT", ligne.cadre, "LEFT", 2, 0)
	ligne.plier:SetText((not estFenetre and depliees[fiche.id]) and "-" or "+")
	montrer(ligne.plier, aDesEnfants)

	-- L'icône de l'addon sur sa ligne principale ; rien si on ne sait pas retrouver son dossier.
	local texture = (element.niveau ~= 1) and O.Icone(dossierDe(element)) or nil
	ligne.icone:ClearAllPoints()
	ligne.icone:SetPoint("LEFT", ligne.cadre, "LEFT", 28 + retrait, 0)
	if texture then ligne.icone:SetTexture(texture) end
	montrer(ligne.icone, texture ~= nil)

	local gauche = 54 + retrait
	local largeurTexte = math.max(60, largeur - gauche - LARGEUR_OUVRIR - 4)
	local precision = R.Precision(mode, not estFenetre and fiche.sorte or nil)
	if aDesEnfants and not depliees[fiche.id] then
		precision = (precision and (precision .. " ") or "") .. element.enfants .. " sous-partie" .. (element.enfants > 1 and "s" or "") .. " : clique « + »."
	end
	ligne.nom:ClearAllPoints()
	ligne.nom:SetPoint("TOPLEFT", ligne.cadre, "TOPLEFT", gauche, precision and -4 or -12)
	ligne.nom:SetWidth(largeurTexte)
	ligne.nom:SetText(nomDe(element))
	ligne.precision:ClearAllPoints()
	ligne.precision:SetPoint("TOPLEFT", ligne.cadre, "TOPLEFT", gauche, -21)
	ligne.precision:SetWidth(largeurTexte)
	ligne.precision:SetText(precision or "")
	montrer(ligne.precision, precision ~= nil)

	montrer(ligne.selection, choix ~= nil and R.Cle(element) == choix.cle)
	ligne.ouvrir:SetText(combat and "Pas en combat" or R.TexteBoutonLigne(mode))
	ligne.ouvrir:SetEnabled(not combat)
end

-- La partie droite : le panneau emprunté, ou une phrase qui dit où sont les options de la ligne
-- choisie, avec un bouton bien visible pour les ouvrir.
local function rafraichirDroite(largeurZone, hauteurZone, empruntee, combat)
	droite.zone:SetSize(largeurZone, hauteurZone)
	-- Le cadre hôte a la taille de la zone que le jeu donne à un canvas, ou moins si la page est
	-- plus petite ; ce qui dépasserait est coupé.
	droite.hote:SetSize(math.min(LARGEUR_CANVAS, largeurZone), math.max(40, math.min(HAUTEUR_CANVAS, hauteurZone - 30)))
	droite.aide:SetWidth(math.max(100, largeurZone - 16))
	local avecBouton = false
	if empruntee then
		droite.titre:SetText(empruntee.nom)
		droite.aide:SetText("")
	elseif choix then
		local element = choix.element
		local mode = modeDe(element)
		droite.titre:SetText(nomDe(element))
		droite.aide:SetText(R.Explication(mode, nomDe(element), element.sorte ~= "fenetre" and element.categorie.sorte or nil, raison))
		droite.action:SetText(combat and "Pas en combat" or R.TexteBouton(mode))
		droite.action:SetEnabled(not combat)
		avecBouton = true
	else
		droite.titre:SetText("Options des addons")
		droite.aide:SetText(AIDE_VIDE)
	end
	montrer(droite.action, avecBouton)
	montrer(droite.hote, empruntee ~= nil)
	montrer(droite.fond, empruntee ~= nil)
end

local function reglerInterrupteur(ici)
	local voulu = ns.ModuleVoulu(MODULE)
	local etat = ici and "Oui" or (voulu and "Indisponible" or "Non")
	ns.pageOptions.etat = etat
	if interrupteur.Regler then
		interrupteur:Regler(ici, etat)
	else
		local couleur = ici and "|cff40ff40" or (voulu and "|cffffaa00" or "|cffffffff")
		interrupteur:SetText(LIBELLE .. " : " .. couleur .. etat .. "|r")
	end
end

rafraichir = function()
	if not cadrePage or enCours then return end
	enCours = true
	local combat = enCombat()
	local empruntee = O.Emprunt()
	local largeur, hauteur = taille(cadrePage)
	local vue = math.max(HAUTEURS.ligne + RECHERCHE, hauteur - HAUT - BAS)
	local largeurListe = math.max(260, math.min(430, math.floor(largeur * 0.38)))

	local categories, fenetres = O.Categories()
	local elements = R.Elements(categories, depliees, fenetres, recherche)
	local positions, total = R.Disposer(elements, HAUTEURS)
	liste.Regler(largeurListe, vue - RECHERCHE, total)
	saisie:SetWidth(math.max(80, largeurListe - 12))

	local nombreLignes, nombreTitres = 0, 0
	for i, element in ipairs(elements) do
		if element.sorte == "titre" then
			nombreTitres = nombreTitres + 1
			local titre = titres[nombreTitres] or creerTitre()
			titre.cadre:ClearAllPoints()
			titre.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -positions[i] - 6)
			titre.cadre:SetWidth(largeurListe)
			titre.texte:SetText(element.texte)
			titre.cadre:Show()
		else
			nombreLignes = nombreLignes + 1
			local ligne = lignes[nombreLignes] or creerLigne()
			ligne.cadre:ClearAllPoints()
			ligne.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -positions[i])
			ligne.cadre:SetWidth(largeurListe)
			remplirLigne(ligne, element, largeurListe, combat)
			ligne.cadre:Show()
		end
	end
	for i = nombreTitres + 1, #titres do titres[i].cadre:Hide() end
	for i = nombreLignes + 1, #lignes do
		lignes[i].element = nil
		lignes[i].cadre:Hide()
	end

	reglerInterrupteur(ns.Actif(MODULE))
	montrer(saisie.invite, recherche == "")
	accroche:SetWidth(math.max(100, largeur - 8))
	texteMessage:SetWidth(math.max(100, largeur - 12))
	if #categories == 0 and #fenetres == 0 then
		dire(O.Disponible() and "Aucun addon n'a de panneau dans les options du jeu." or "Le panneau d'options du jeu est introuvable : la liste est vide.")
	elseif #elements == 0 then
		dire("Aucun addon ne correspond à « " .. recherche .. " ». Échap vide la recherche.")
	end
	rafraichirDroite(math.max(120, largeur - largeurListe - LARGEUR_BARRE - ESPACE), vue, empruntee, combat)
	enCours = false
end
ns.pageOptions.rafraichir = rafraichir

-- En quittant la page ou la fenêtre : on rend ce qu'on a emprunté, et le clavier.
local function cacher()
	if saisie then saisie:ClearFocus() end
	O.Rendre("page quittée")
end

local function basculer()
	local voulu = not ns.ModuleVoulu(MODULE)
	ns.ReglerModule(MODULE, voulu)
	afficher()
	local module = ns.modules[MODULE]
	if not voulu then
		dire("Affichage ici éteint : tout a été rendu. Les options s'ouvrent dans le jeu.")
	elseif ns.Actif(MODULE) then
		dire("Affichage ici allumé : clique sur une ligne pour voir ses options à droite.")
	elseif ZantDB.arret then
		dire("L'arrêt d'urgence est actif : l'affichage ici reste éteint.")
	else
		dire("Impossible d'allumer l'affichage ici : " .. tostring(module.raison or module.etat) .. ".")
	end
end
ns.pageOptions.basculer = basculer

-- La zone « Chercher un addon ». Un EditBox ordinaire sur le modèle du jeu « InputBoxTemplate »
-- (Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml:4-11 et 70 : rien de sécurisé).
-- SetAutoFocus, SetMaxLetters, GetText, SetText, ClearFocus : SimpleEditBoxAPIDocumentation.lua:616,
-- 769, 335, 891, 20. Scripts employés par le jeu sur ses propres zones de saisie : OnEscapePressed
-- (InputBoxTemplates.xml:7), OnTextChanged (:199), OnEnterPressed (Shared/Frame/EventEditBox.xml:16).
-- Tant qu'elle a le clavier, Échap lui revient (comme le modèle, qui lui fait lâcher le clavier) :
-- un premier Échap vide la recherche, un second lâche le clavier, le suivant ferme zant.
local function creerRecherche(cadre)
	saisie = CreateFrame("EditBox", nil, cadre, "InputBoxTemplate")
	saisie:SetSize(200, 20)
	saisie:SetPoint("TOPLEFT", cadre, "TOPLEFT", 8, -HAUT - 2)
	saisie:SetAutoFocus(false)
	saisie:SetMaxLetters(40)
	saisie.invite = saisie:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	saisie.invite:SetPoint("LEFT", saisie, "LEFT", 2, 0)
	saisie.invite:SetText("Chercher un addon")
	saisie:SetScript("OnTextChanged", function(self)
		local texte = lisible(self:GetText(), "string") or ""
		if texte == recherche then return end
		recherche = texte
		liste.position = 0
		rafraichir()
		if recherche == "" then dire("") end
	end)
	saisie:SetScript("OnEscapePressed", function(self)
		if recherche ~= "" then self:SetText("") else self:ClearFocus() end
	end)
	saisie:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
end

local function creer(cadre)
	cadrePage = cadre

	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Options des addons")

	accroche = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	accroche:SetPoint("TOPLEFT", 4, -28)
	accroche:SetJustifyH("LEFT")
	accroche:SetJustifyV("TOP")
	accroche:SetText(ACCROCHE)

	-- L'interrupteur commun (Fenetre.lua, S.Interrupteur) ; sans lui, un bouton du jeu.
	if type(S.Interrupteur) == "function" then
		local libelle = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		libelle:SetPoint("TOPLEFT", 4, -66)
		libelle:SetText(LIBELLE)
		interrupteur = S.Interrupteur(cadre, { largeur = 130, hauteur = 24, texteOui = "Oui", texteNon = "Non", non = "gris", surClic = basculer })
		interrupteur:SetPoint("LEFT", libelle, "RIGHT", 12, 0)
	else
		interrupteur = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
		interrupteur:SetSize(300, 24)
		interrupteur:SetPoint("TOPLEFT", 4, -60)
		interrupteur:SetScript("OnClick", basculer)
	end

	texteMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMessage:SetPoint("BOTTOMLEFT", cadre, "BOTTOMLEFT", 4, 6)
	texteMessage:SetJustifyH("LEFT")
	texteMessage:SetWordWrap(false)
	texteMessage:SetTextColor(1, 0.82, 0)

	creerRecherche(cadre)
	liste = creerListe(cadre, HAUT + RECHERCHE, HAUTEURS.ligne)

	-- À droite : le nom de la ligne choisie, puis son panneau (cadre hôte) ou une explication et
	-- un bouton pour ouvrir ses options ailleurs.
	droite.zone = CreateFrame("Frame", nil, cadre)
	droite.zone:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, -HAUT)
	droite.titre = droite.zone:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	droite.titre:SetPoint("TOPLEFT", 0, 0)
	droite.aide = droite.zone:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	droite.aide:SetPoint("TOPLEFT", 0, -34)
	droite.aide:SetJustifyH("LEFT")
	droite.aide:SetJustifyV("TOP")
	droite.action = CreateFrame("Button", nil, droite.zone, "UIPanelButtonTemplate")
	droite.action:SetSize(220, 30)
	droite.action:SetPoint("TOPLEFT", droite.aide, "BOTTOMLEFT", 0, -16)
	droite.action:SetScript("OnClick", function()
		if choix then ouvrir(choix.element) end
	end)
	droite.hote = CreateFrame("Frame", nil, droite.zone)
	droite.hote:SetPoint("TOPLEFT", droite.zone, "TOPLEFT", 0, -30)
	droite.hote:SetClipsChildren(true)
	-- Quoi qu'il arrive à la page (autre page, fenêtre fermée, Échap), le panneau repart avec elle.
	droite.hote:SetScript("OnHide", function() O.Rendre("page quittée") end)
	droite.fond = droite.zone:CreateTexture(nil, "BACKGROUND")
	droite.fond:SetAllPoints(droite.hote)
	droite.fond:SetColorTexture(0, 0, 0, 0.55)

	local p = ns.pageOptions
	p.liste, p.interrupteur, p.message, p.accroche, p.saisie = liste, interrupteur, texteMessage, accroche, saisie
end

-- Un panneau rendu sans clic (options du jeu ouvertes, combat, repris) : la droite dit pourquoi.
O.quandRendu = function(pourquoi)
	if not cadrePage or enChoix then return end
	local texte = R.RAISONS_RENDU[pourquoi]
	if texte then raison = texte end
	if enCours or not visible() then return end
	rafraichir()
	if texte then dire(texte) end
end

-- Les boutons d'ouverture se grisent en combat et reviennent après, et le panneau affiché avant
-- le combat revient tout seul.
-- (PLAYER_REGEN_DISABLED part juste avant le verrouillage : on retient l'annonce nous-mêmes.)
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	combatAnnonce = true
	if visible() then rafraichir() end
end)
ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	combatAnnonce = false
	if visible() then afficher() end
end)

ns.Page({
	id = "optionsaddons", titre = "Options des addons", ordre = 910, groupe = "reglages",
	icone = { "Interface\\Icons\\inv_misc_enggizmos_19" }, -- Blizzard_Collections/Classic/Blizzard_HeirloomCollection.lua:20
	creer = creer, afficher = afficher, cacher = cacher,
})
