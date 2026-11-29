-- zant, page « Raccourcis » : tous les raccourcis clavier qui ne sont pas ceux du jeu de base,
-- rangés par addon, « zant » en premier. Pour chacun : son nom, sa ou ses touches, « Changer »
-- (on appuie sur la nouvelle touche) et « Enlever ». Par groupe : « Ouvrir dans le jeu ».
-- Rien ne change sans clic ; une touche déjà prise demande un second clic ; rien en combat.
-- La logique est dans modules/OptionsAddons.lua (lecture, écriture) et OptionsAddonsRegles.lua
-- (regroupement, textes). La liste défilante vient de PageOptionsAddons.lua.
--
-- Capture d'une touche : un cadre à nous dont le clavier n'est allumé que pendant l'attente
-- (EnableKeyboard : SimpleFrameAPIDocumentation.lua:247 ; script OnKeyDown posé puis retiré, comme
-- Blizzard_Settings_Shared/Blizzard_Keybindings.lua:26-38). Tant qu'il écoute, il garde toutes les
-- touches pour lui, Échap comprise : la fenêtre ne se ferme pas. Trois addons installés font de
-- même (KeepOrToss/Sheets.lua:690-731, ForeverDungeonJournal/Systems/SettingsPanel.lua:805-873).
local _, ns = ...

local S = ns.Style
local R = ns.OptionsRegles
local O = ns.OptionsAddons
local P = ns.pageOptions

local HAUT, BAS = 76, 30
local HAUTEURS = { titre = 38, ligne = 30 }
local LARGEUR_BARRE = 22
local LARGEUR_BOUTON, LARGEUR_SECTION = 96, 150
local ACCROCHE = "Les raccourcis de tes addons. « Changer » : appuie ensuite sur la touche voulue (Échap pour annuler). Les raccourcis du jeu lui-même se règlent dans ses options."
local ATTENTE = "Appuie sur la touche voulue (Échap pour annuler)"
local ESTOMPE = 0.3 -- opacité du reste de la page pendant qu'une ligne attend sa touche
local AUCUNE = "|cff808080aucune touche|r"

local cadrePage, liste, capture
local lignes, titres = {}, {}
local accroche, texteMessage
-- nil, { sorte = "attente", action = } ou { sorte = "confirmation", action = , accord = , autre = (nom lisible) }
local etat
local combatAnnonce = false

-- Accès pour les essais à blanc.
ns.pageRaccourcis = { lignes = lignes, titres = titres }

local function dire(message)
	if texteMessage then texteMessage:SetText(message or "") end
end

local function visible()
	local fenetre = ns.Fenetre()
	return cadrePage ~= nil and cadrePage:IsShown() and fenetre ~= nil and fenetre:IsShown() and ns.PageCourante() ~= nil and ns.PageCourante().id == "raccourcis"
end

local function enCombat()
	return combatAnnonce or InCombatLockdown() == true
end

local rafraichir

-- Arrête d'écouter le clavier et oublie ce qui était en attente. Sans effet s'il n'y avait rien.
local function abandonner()
	if capture then
		capture:EnableKeyboard(false)
		capture:SetScript("OnKeyDown", nil)
	end
	local avait = etat ~= nil
	etat = nil
	return avait
end

local function appliquer(action, accord)
	abandonner()
	local _, message = O.Lier(action, accord)
	rafraichir()
	dire(message)
end

-- Une touche pressée pendant l'attente.
local function surTouche(_, touche)
	if not etat or etat.sorte ~= "attente" then return end
	if touche == "ESCAPE" then
		abandonner()
		rafraichir()
		dire("Annulé : rien n'a changé.")
		return
	end
	local accord = O.Accord(touche)
	if not accord then return end -- Maj, Ctrl, Alt seules : on attend la vraie touche
	local action = etat.action
	abandonner()
	if enCombat() then
		rafraichir()
		dire("Pas en combat : rien n'a changé.")
		return
	end
	local autre, nomAutre = O.Conflit(accord, action)
	if autre then
		etat = { sorte = "confirmation", action = action, accord = accord, autre = nomAutre }
		rafraichir()
		dire(R.PhraseConflit(O.NomTouche(accord), nomAutre))
		return
	end
	appliquer(action, accord)
end

-- Clic sur le bouton de gauche d'une ligne : « Changer », « Annuler » (en attente) ou « Confirmer ».
local function cliquerChanger(action)
	if etat and etat.action == action then
		if etat.sorte == "confirmation" then
			appliquer(action, etat.accord)
		else
			abandonner()
			rafraichir()
			dire("Annulé : rien n'a changé.")
		end
		return
	end
	abandonner()
	if enCombat() then
		rafraichir()
		dire("Pas en combat : les raccourcis ne se changent pas pendant un combat.")
		return
	end
	etat = { sorte = "attente", action = action }
	capture:SetScript("OnKeyDown", surTouche)
	capture:EnableKeyboard(true)
	rafraichir()
	dire("Appuie maintenant sur la touche voulue, avec Maj, Ctrl ou Alt si tu veux. Échap pour annuler.")
end

-- Clic sur le bouton de droite : « Enlever », ou « Annuler » pendant une confirmation.
local function cliquerEnlever(action)
	if etat and etat.action == action then
		abandonner()
		rafraichir()
		dire("Annulé : rien n'a changé.")
		return
	end
	abandonner()
	local _, message = O.Delier(action)
	rafraichir()
	dire(message)
end

local function creerTitre()
	local titre = {}
	titre.cadre = CreateFrame("Frame", nil, liste.cadre)
	titre.cadre:SetHeight(HAUTEURS.titre - 10)
	titre.fond = titre.cadre:CreateTexture(nil, "BACKGROUND")
	titre.fond:SetAllPoints()
	titre.fond:SetColorTexture(1, 1, 1, 0.07)
	titre.texte = titre.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre.texte:SetPoint("LEFT", 6, 0)
	titre.texte:SetJustifyH("LEFT")
	titre.texte:SetWordWrap(false)
	titre.ouvrir = CreateFrame("Button", nil, titre.cadre, "UIPanelButtonTemplate")
	titre.ouvrir:SetSize(LARGEUR_SECTION - 6, 22)
	titre.ouvrir:SetPoint("RIGHT", titre.cadre, "RIGHT", -2, 0)
	titre.ouvrir:SetScript("OnClick", function()
		if not titre.groupe then return end
		abandonner()
		local _, message = O.OuvrirSection(titre.groupe.section)
		rafraichir()
		dire(message)
	end)
	titres[#titres + 1] = titre
	return titre
end

local function creerLigne()
	local ligne = {}
	ligne.cadre = CreateFrame("Frame", nil, liste.cadre)
	ligne.cadre:SetHeight(HAUTEURS.ligne - 2)
	ligne.nom = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	ligne.nom:SetPoint("LEFT", 14, 0)
	ligne.nom:SetJustifyH("LEFT")
	ligne.nom:SetWordWrap(false)
	ligne.touches = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	ligne.touches:SetJustifyH("LEFT")
	ligne.touches:SetWordWrap(false)
	-- Pendant l'attente d'une touche : un fond doré et la consigne en gros, à la place des touches.
	ligne.fond = ligne.cadre:CreateTexture(nil, "BACKGROUND")
	ligne.fond:SetAllPoints()
	ligne.fond:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.22)
	ligne.fond:Hide()
	ligne.attente = ligne.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	ligne.attente:SetJustifyH("LEFT")
	ligne.attente:SetWordWrap(false)
	ligne.attente:SetText(ATTENTE)
	ligne.attente:Hide()
	ligne.enlever = CreateFrame("Button", nil, ligne.cadre, "UIPanelButtonTemplate")
	ligne.enlever:SetSize(LARGEUR_BOUTON - 6, 22)
	ligne.enlever:SetPoint("RIGHT", ligne.cadre, "RIGHT", -2, 0)
	ligne.enlever:SetScript("OnClick", function()
		if ligne.raccourci then cliquerEnlever(ligne.raccourci.action) end
	end)
	ligne.changer = CreateFrame("Button", nil, ligne.cadre, "UIPanelButtonTemplate")
	ligne.changer:SetSize(LARGEUR_BOUTON - 6, 22)
	ligne.changer:SetPoint("RIGHT", ligne.enlever, "LEFT", -6, 0)
	ligne.changer:SetScript("OnClick", function()
		if ligne.raccourci then cliquerChanger(ligne.raccourci.action) end
	end)
	lignes[#lignes + 1] = ligne
	return ligne
end

local function remplirLigne(ligne, raccourci, largeur, combat)
	ligne.raccourci = raccourci
	local largeurNom = math.max(120, math.floor((largeur - 2 * LARGEUR_BOUTON - 30) * 0.55))
	ligne.nom:SetWidth(largeurNom)
	ligne.nom:SetText(raccourci.nom)
	ligne.touches:ClearAllPoints()
	ligne.touches:SetPoint("LEFT", ligne.cadre, "LEFT", 14 + largeurNom + 10, 0)
	ligne.touches:SetWidth(math.max(80, largeur - largeurNom - 2 * LARGEUR_BOUTON - 40))

	local ici = etat ~= nil and etat.action == raccourci.action
	local touches = O.TexteTouches(raccourci.touches)
	-- Une ligne attend sa touche : elle seule reste nette, tout le reste de la page est estompé.
	local attente = etat ~= nil and etat.sorte == "attente"
	local attendIci = attente and ici
	ligne.cadre:SetAlpha((attente and not ici) and ESTOMPE or 1)
	ligne.attente:ClearAllPoints()
	ligne.attente:SetPoint("LEFT", ligne.cadre, "LEFT", 14 + largeurNom + 10, 0)
	ligne.attente:SetWidth(math.max(80, largeur - largeurNom - LARGEUR_BOUTON - 40))
	if attendIci then
		ligne.fond:Show()
		ligne.attente:Show()
		ligne.touches:Hide()
	else
		ligne.fond:Hide()
		ligne.attente:Hide()
		ligne.touches:Show()
	end
	if attendIci then
		ligne.touches:SetText("")
		ligne.changer:SetText("Annuler")
		ligne.changer:SetEnabled(true)
		ligne.enlever:Hide()
	elseif ici then
		ligne.touches:SetText("|cffffaa00" .. O.NomTouche(etat.accord) .. " : déjà utilisée par " .. etat.autre .. "|r")
		ligne.changer:SetText("Confirmer")
		ligne.changer:SetEnabled(not combat)
		ligne.enlever:SetText("Annuler")
		ligne.enlever:SetEnabled(true)
		ligne.enlever:Show()
	else
		ligne.touches:SetText(touches or AUCUNE)
		ligne.changer:SetText(combat and "Pas en combat" or "Changer")
		ligne.changer:SetEnabled(not combat)
		ligne.enlever:SetText("Enlever")
		ligne.enlever:SetEnabled(not combat and touches ~= nil)
		ligne.enlever:Show()
	end
end

rafraichir = function()
	if not cadrePage then return end
	local combat = enCombat()
	local largeur, hauteur = P.Taille(cadrePage)
	local vue = math.max(HAUTEURS.ligne, hauteur - HAUT - BAS)
	local largeurListe = math.max(300, largeur - LARGEUR_BARRE)
	local groupes = O.Groupes()
	local elements = R.ElementsRaccourcis(groupes)
	local positions, total = R.Disposer(elements, HAUTEURS)
	liste.Regler(largeurListe, vue, total)

	-- Le raccourci en attente a disparu de la liste (addon déchargé…) : on n'attend plus rien.
	if etat then
		local trouve = false
		for _, element in ipairs(elements) do
			if element.sorte == "ligne" and element.raccourci.action == etat.action then trouve = true end
		end
		if not trouve then abandonner() end
	end

	local attente = etat ~= nil and etat.sorte == "attente"
	accroche:SetAlpha(attente and ESTOMPE or 1)
	local nombreLignes, nombreTitres = 0, 0
	for i, element in ipairs(elements) do
		if element.sorte == "titre" then
			nombreTitres = nombreTitres + 1
			local titre = titres[nombreTitres] or creerTitre()
			titre.groupe = element.groupe
			titre.cadre:ClearAllPoints()
			titre.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -positions[i] - 8)
			titre.cadre:SetWidth(largeurListe)
			titre.texte:SetWidth(math.max(80, largeurListe - LARGEUR_SECTION - 16))
			titre.texte:SetText(element.groupe.titre)
			titre.ouvrir:SetText(combat and "Pas en combat" or "Ouvrir dans le jeu")
			titre.ouvrir:SetEnabled(not combat)
			titre.cadre:SetAlpha(attente and ESTOMPE or 1)
			titre.cadre:Show()
		else
			nombreLignes = nombreLignes + 1
			local ligne = lignes[nombreLignes] or creerLigne()
			ligne.cadre:ClearAllPoints()
			ligne.cadre:SetPoint("TOPLEFT", liste.cadre, "TOPLEFT", 0, -positions[i])
			ligne.cadre:SetWidth(largeurListe)
			remplirLigne(ligne, element.raccourci, largeurListe, combat)
			ligne.cadre:Show()
		end
	end
	for i = nombreTitres + 1, #titres do
		titres[i].groupe = nil
		titres[i].cadre:Hide()
	end
	for i = nombreLignes + 1, #lignes do
		lignes[i].raccourci = nil
		lignes[i].cadre:Hide()
	end

	accroche:SetWidth(math.max(100, largeur - 8))
	texteMessage:SetWidth(math.max(100, largeur - 12))
	if #groupes == 0 then dire("Aucun addon chargé ne déclare de raccourci.") end
end
ns.pageRaccourcis.rafraichir = rafraichir

-- En quittant la page ou la fenêtre : on rend le clavier.
local function cacher()
	if abandonner() then dire("") end
end

local function creer(cadre)
	cadrePage = cadre

	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Raccourcis")

	accroche = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	accroche:SetPoint("TOPLEFT", 4, -28)
	accroche:SetJustifyH("LEFT")
	accroche:SetJustifyV("TOP")
	accroche:SetText(ACCROCHE)

	texteMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMessage:SetPoint("BOTTOMLEFT", cadre, "BOTTOMLEFT", 4, 6)
	texteMessage:SetJustifyH("LEFT")
	texteMessage:SetWordWrap(false)
	texteMessage:SetTextColor(S.OR[1], S.OR[2], S.OR[3])

	liste = P.CreerListe(cadre, HAUT, HAUTEURS.ligne * 2)

	-- Le cadre qui écoute le clavier. Éteint tant qu'on n'a pas cliqué « Changer » ; s'il est
	-- caché avec la page, il rend le clavier.
	capture = CreateFrame("Frame", nil, cadre)
	capture:SetSize(1, 1)
	capture:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, 0)
	capture:EnableKeyboard(false)
	capture:SetScript("OnHide", cacher)

	local p = ns.pageRaccourcis
	p.liste, p.capture, p.message, p.accroche = liste, capture, texteMessage, accroche
end

-- Un raccourci a changé (ici, dans les options du jeu, ou par un autre addon) : on relit.
ns.Ecouter("UPDATE_BINDINGS", function()
	if visible() then rafraichir() end
end)

-- Début d'un combat : on n'attend plus de touche, et les boutons se grisent.
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	combatAnnonce = true
	local avait = abandonner()
	if visible() then
		rafraichir()
		if avait then dire("Combat : le changement de touche est annulé, rien n'a changé.") end
	end
end)
ns.Ecouter("PLAYER_REGEN_ENABLED", function()
	combatAnnonce = false
	if visible() then rafraichir() end
end)

ns.Page({
	id = "raccourcis", titre = "Raccourcis", ordre = 920, groupe = "reglages",
	icone = { "Interface\\Icons\\INV_Misc_Key_05" }, -- Blizzard_PetBattleUI/Shared/Blizzard_PetBattleUI.lua:895
	creer = creer, afficher = rafraichir, cacher = cacher,
})
