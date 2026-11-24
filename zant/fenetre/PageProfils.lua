-- zant, page « Profils » : à gauche une carte par profil (icône, nom, ce qu'il changerait, ses
-- boutons) ; à droite un panneau qui montre ce qui va se passer AVANT de le faire (liste courte
-- des changements, nom à saisir, confirmation de suppression) et le bouton « Revenir à mes
-- réglages d'avant ». Aucune fenêtre du jeu (pas de StaticPopup) : tout se confirme dans la page.
-- Rien de sécurisé ici. Modèles employés : UIPanelButtonTemplate et InputBoxTemplate, déjà au
-- registre (noyau/Dependances.lua, « modeles »). Méthodes de la zone de saisie : SetAutoFocus,
-- SetMaxLetters, GetText, SetText, ClearFocus, SetFocus, HighlightText
-- (SimpleEditBoxAPIDocumentation.lua:616, 769, 335, 891, 20, 668, 435).
local _, ns = ...

local S = ns.Style
local R = ns.ProfilsRegles
local P = ns.Profils

local LARGEUR_PANNEAU = 340
local LIGNES_MAXI = 14 -- changements listés avant « ... et N autres »

-- L'icône de la page et du module : Blizzard_Collections/Classic/Blizzard_Wardrobe.lua:122.
local ICONE = "Interface\\Icons\\inv_chest_cloth_17"

-- Les icônes d'un profil : celles que la fenêtre connaît déjà (ns.Style.ICONES, chacune citée
-- dans Fenetre.lua). Une entrée absente donne le point d'interrogation, jamais une erreur.
local ICONES_PROFIL = {
	balade = "zone", donjon = "donjons", peche = "peche", combat = "durabilite", boss = "boss",
	discret = "situations", commerce = "economie", quetes = "quetes", equipement = "equipement", etoile = "etincelles",
}

local cartes = {}  -- cadres des cartes, dans l'ordre
local attente      -- { action = "appliquer" | "maj" | "renommer" | "supprimer" | "nouveau" | "exemples", nom = }
local message = "" -- la dernière phrase dite au joueur
local cadrePage, bandeau, panneau
local rafraichir

-- Accès pour les essais à blanc.
ns.pageProfils = { cartes = cartes }
local acces = ns.pageProfils

local AIDE = "Un profil garde une photo de tes réglages zant : modules activés, mode cinéma, carte et minimap, infobulles et sacs, tiroir de minimap, pêche, émotes.\n\n"
	.. "« Appliquer » remet ces réglages d'un coup. Avant de le faire, zant te montre ici ce qui va changer.\n\n"
	.. "« Mettre à jour » : le profil prend tes réglages du moment.\n\n"
	.. "Au clavier ou dans une macro : /zant profil suivi du nom.\n\n"
	.. "Un profil ne garde pas : la vue mémorisée du mode cinéma, les positions des fenêtres, tes listes (objets à garder ou à vendre, boutons rangés dans le tiroir) ni tes raccourcis."

local function poserIcone(texture, icone)
	return S.Icone(texture, S.ICONES[ICONES_PROFIL[R.Icone(icone)] or ""])
end

local function dire(texte, reussi)
	if reussi == false then
		message = "|cffff6050" .. texte .. "|r"
	else
		message = "|cff60e060" .. texte .. "|r"
	end
end

local function bouton(parent, texte, largeur, surClic)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(largeur, 22)
	b:SetText(texte)
	b:SetScript("OnClick", surClic)
	return b
end

---------------------------------------------------------------------------
-- Le panneau de droite
---------------------------------------------------------------------------
local function texteSaisi()
	local texte = panneau.saisie:GetText()
	if type(texte) ~= "string" or (issecretvalue ~= nil and issecretvalue(texte)) then return "" end
	return texte
end

local function montrerSaisie(texte)
	panneau.saisie:SetText(texte or "")
	panneau.saisie:Show()
	panneau.saisie:SetFocus()
	panneau.saisie:HighlightText()
end

-- Ce que montre le panneau pour l'action en attente : titre, lignes, texte du bouton de confirmation.
local function decrire(photoActuelle)
	local profil
	if attente.nom then profil = select(2, P.Trouver(attente.nom)) end
	local action = attente.action
	if action == "nouveau" then
		return "Nouveau profil", { "Il gardera la photo de tes réglages actuels (" .. R.Pluriel(R.Compter(photoActuelle), "réglage") .. ").", "", "Son nom :" }, "Créer"
	elseif action == "exemples" then
		local lignes = { "Trois profils pour commencer. Chacun est une copie de tes réglages actuels, avec quelques différences :", "" }
		for _, exemple in ipairs(P.ApercuExemples()) do
			lignes[#lignes + 1] = "|cffffd100" .. exemple.nom .. "|r. " .. exemple.note
			for _, raison in ipairs(exemple.raisons) do lignes[#lignes + 1] = "  - " .. raison end
			lignes[#lignes + 1] = ""
		end
		lignes[#lignes + 1] = "Les créer ne change rien à tes réglages. Tu les ajustes ensuite avec « Mettre à jour »."
		return "Profils d'exemple", lignes, "Créer les profils"
	end
	if not profil then return nil end
	if action == "appliquer" then
		local differences, ecartes = P.Differences(profil.photo, photoActuelle)
		local lignes = {}
		if profil.note then lignes[#lignes + 1], lignes[#lignes + 2] = profil.note, "" end
		if #differences == 0 then
			lignes[#lignes + 1] = "Rien à changer : tes réglages sont déjà ceux de ce profil."
		else
			lignes[#lignes + 1] = "Ce qui va changer (" .. #differences .. ") :"
			for _, ligne in ipairs(R.Lignes(differences, LIGNES_MAXI)) do lignes[#lignes + 1] = "- " .. ligne end
		end
		for _, ligne in ipairs(R.LignesEcartes(ecartes)) do lignes[#lignes + 1] = "|cffffaa00" .. ligne .. "|r" end
		if InCombatLockdown() then lignes[#lignes + 1] = "|cffffaa00Tu es en combat : le profil sera appliqué à la fin du combat.|r" end
		return "Appliquer « " .. profil.nom .. " » ?", lignes, "Appliquer"
	elseif action == "maj" then
		local differences = P.Differences(profil.photo, photoActuelle)
		local lignes = { "Le profil va prendre tes réglages actuels." }
		if #differences == 0 then
			lignes[#lignes + 1] = "Il est déjà à jour : rien ne changera."
		else
			lignes[#lignes + 1] = "Ce qui change dans le profil (" .. #differences .. ") :"
			for _, ligne in ipairs(R.Lignes(differences, LIGNES_MAXI, true)) do lignes[#lignes + 1] = "- " .. ligne end
		end
		return "Mettre à jour « " .. profil.nom .. " » avec mes réglages actuels ?", lignes, "Mettre à jour"
	elseif action == "renommer" then
		return "Renommer « " .. profil.nom .. " »", { "Le nouveau nom :" }, "Renommer"
	elseif action == "supprimer" then
		return "Supprimer « " .. profil.nom .. " » ?", { "Le profil sera effacé pour de bon.", "Tes réglages actuels ne changent pas." }, "Supprimer"
	end
	return nil
end

local function dessinerPanneau(photoActuelle, etat)
	local titre, lignes, confirmer
	if attente then
		titre, lignes, confirmer = decrire(photoActuelle)
		if not titre then attente = nil end
	end
	if attente then
		panneau.titre:SetText(titre)
		panneau.texte:SetText(table.concat(lignes, "\n"))
		panneau.confirmer:SetText(confirmer)
		panneau.confirmer:Show()
		panneau.annuler:Show()
		if attente.action ~= "renommer" and attente.action ~= "nouveau" then panneau.saisie:Hide() end
	else
		panneau.titre:SetText("Comment ça marche")
		panneau.texte:SetText(AIDE)
		panneau.confirmer:Hide()
		panneau.annuler:Hide()
		panneau.saisie:Hide()
	end
	panneau.message:SetText(message)

	if etat.attente then
		panneau.avant:SetText("|cffffaa00« " .. etat.attente .. " » attend la fin du combat.|r")
	elseif etat.avant then
		panneau.avant:SetText("Annule le profil « " .. tostring(etat.avant.pour) .. " », appliqué le " .. tostring(etat.avant.date) .. ".")
	else
		panneau.avant:SetText("Rien à annuler pour l'instant.")
	end
	panneau.revenir:SetEnabled(etat.avant ~= nil)
	if etat.attente then panneau.oublier:Show() else panneau.oublier:Hide() end
end

local function demander(action, nom)
	attente = { action = action, nom = nom }
	message = ""
	if action == "renommer" then
		montrerSaisie(nom)
	elseif action == "nouveau" then
		montrerSaisie(R.NomLibre(P.Liste(), "Mon profil"))
	end
	rafraichir()
end

local function annuler()
	attente = nil
	if panneau then panneau.saisie:ClearFocus() end
	rafraichir()
end

local function confirmer()
	if not attente then return end
	local action, nom = attente.action, attente.nom
	local reussi, phrase
	if action == "appliquer" then
		reussi, phrase = P.Appliquer(nom)
		-- En combat : rien n'est fait tout de suite, ce n'est pas un échec.
		if not reussi and P.Etat().attente then reussi = true end
	elseif action == "maj" then
		reussi, phrase = P.MettreAJour(nom)
	elseif action == "renommer" then
		reussi, phrase = P.Renommer(nom, texteSaisi())
	elseif action == "supprimer" then
		reussi, phrase = P.Supprimer(nom)
	elseif action == "nouveau" then
		reussi, phrase = P.Creer(texteSaisi())
	elseif action == "exemples" then
		reussi, phrase = P.CreerExemples()
	end
	dire(phrase or "", reussi)
	-- Un nom refusé : on reste sur la saisie, pour corriger.
	if reussi or (action ~= "renommer" and action ~= "nouveau") then
		attente = nil
		panneau.saisie:ClearFocus()
	end
	rafraichir()
end

local function creerPanneau(cadre)
	panneau = CreateFrame("Frame", nil, cadre)
	panneau:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, 0)
	panneau:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", 0, 0)
	panneau:SetWidth(LARGEUR_PANNEAU)
	S.Panneau(panneau, 0.3)

	panneau.titre = panneau:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	panneau.titre:SetPoint("TOPLEFT", panneau, "TOPLEFT", 12, -10)
	panneau.titre:SetPoint("TOPRIGHT", panneau, "TOPRIGHT", -12, -10)
	panneau.titre:SetJustifyH("LEFT")
	S.Trait(panneau, -52)

	panneau.texte = panneau:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panneau.texte:SetPoint("TOPLEFT", panneau, "TOPLEFT", 12, -60)
	panneau.texte:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -12, 216)
	panneau.texte:SetJustifyH("LEFT")
	panneau.texte:SetJustifyV("TOP")

	panneau.saisie = CreateFrame("EditBox", nil, panneau, "InputBoxTemplate")
	panneau.saisie:SetSize(LARGEUR_PANNEAU - 36, 20)
	panneau.saisie:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 18, 186)
	panneau.saisie:SetAutoFocus(false)
	panneau.saisie:SetMaxLetters(R.NOM_MAX)
	panneau.saisie:SetScript("OnEnterPressed", confirmer)
	panneau.saisie:SetScript("OnEscapePressed", annuler)
	panneau.saisie:Hide()

	panneau.confirmer = bouton(panneau, "Confirmer", 150, confirmer)
	panneau.confirmer:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 12, 154)
	panneau.annuler = bouton(panneau, "Annuler", 110, annuler)
	panneau.annuler:SetPoint("LEFT", panneau.confirmer, "RIGHT", 6, 0)

	panneau.message = panneau:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	panneau.message:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 12, 92)
	panneau.message:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -12, 92)
	panneau.message:SetHeight(56)
	panneau.message:SetJustifyH("LEFT")
	panneau.message:SetJustifyV("TOP")

	local trait = panneau:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 4, 84)
	trait:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -8, 84)
	trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)

	panneau.revenir = bouton(panneau, "Revenir à mes réglages d'avant", LARGEUR_PANNEAU - 24, function()
		local reussi, phrase = P.Revenir()
		attente = nil
		dire(phrase, reussi)
		rafraichir()
	end)
	panneau.revenir:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 12, 52)

	panneau.avant = panneau:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	panneau.avant:SetPoint("BOTTOMLEFT", panneau, "BOTTOMLEFT", 12, 20)
	panneau.avant:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -12, 20)
	panneau.avant:SetHeight(26)
	panneau.avant:SetJustifyH("LEFT")
	panneau.avant:SetJustifyV("TOP")

	panneau.oublier = bouton(panneau, "Ne plus attendre", 130, function()
		P.AnnulerAttente()
		dire("Le profil en attente ne sera pas appliqué.")
		rafraichir()
	end)
	panneau.oublier:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMRIGHT", -12, 2)
	panneau.oublier:Hide()

	acces.panneau = panneau
	acces.confirmer, acces.annuler, acces.saisie, acces.revenir = panneau.confirmer, panneau.annuler, panneau.saisie, panneau.revenir
end

---------------------------------------------------------------------------
-- Les cartes
---------------------------------------------------------------------------
local function creerCarte(parent, rang)
	local carte = CreateFrame("Frame", nil, parent)
	carte.parent = parent
	carte:SetHeight(72)
	S.Panneau(carte, 0.3)

	-- Le liseré doré à gauche : allumé pour le profil appliqué en dernier.
	carte.repere = carte:CreateTexture(nil, "ARTWORK")
	carte.repere:SetWidth(3)
	carte.repere:SetPoint("TOPLEFT", carte, "TOPLEFT", 0, 0)
	carte.repere:SetPoint("BOTTOMLEFT", carte, "BOTTOMLEFT", 0, 0)
	carte.repere:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 1)

	-- L'icône est un bouton : un clic passe à l'icône suivante.
	carte.icone = CreateFrame("Button", nil, carte)
	carte.icone:SetSize(44, 44)
	carte.icone:SetPoint("LEFT", carte, "LEFT", 12, 0)
	carte.image = carte.icone:CreateTexture(nil, "ARTWORK")
	carte.image:SetAllPoints(carte.icone)
	carte.icone:SetScript("OnClick", function()
		if carte.nomProfil then P.ChangerIcone(carte.nomProfil) end
		rafraichir()
	end)
	carte.icone:SetScript("OnEnter", function(self)
		local infobulle = ns.Resoudre("GameTooltip")
		if type(infobulle) ~= "table" then return end
		infobulle:SetOwner(self, "ANCHOR_RIGHT")
		infobulle:SetText("Clic : changer d'icône")
		infobulle:Show()
	end)
	carte.icone:SetScript("OnLeave", function()
		local infobulle = ns.Resoudre("GameTooltip")
		if type(infobulle) == "table" then infobulle:Hide() end
	end)

	carte.nom = carte:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	carte.nom:SetPoint("TOPLEFT", carte, "TOPLEFT", 68, -6)
	carte.etat = carte:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	carte.etat:SetPoint("LEFT", carte.nom, "RIGHT", 12, 0)
	carte.etat:SetPoint("RIGHT", carte, "RIGHT", -8, 0)
	carte.etat:SetJustifyH("LEFT")
	carte.etat:SetWordWrap(false)

	carte.resume = carte:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	carte.resume:SetPoint("TOPLEFT", carte, "TOPLEFT", 68, -27)
	carte.resume:SetPoint("TOPRIGHT", carte, "TOPRIGHT", -8, -27)
	carte.resume:SetJustifyH("LEFT")
	carte.resume:SetWordWrap(false)
	carte.resume:SetTextColor(0.8, 0.8, 0.8)

	local function action(nom) return function() if carte.nomProfil then demander(nom, carte.nomProfil) end end end
	carte.appliquer = bouton(carte, "Appliquer", 100, action("appliquer"))
	carte.appliquer:SetPoint("BOTTOMLEFT", carte, "BOTTOMLEFT", 68, 5)
	carte.maj = bouton(carte, "Mettre à jour", 116, action("maj"))
	carte.maj:SetPoint("LEFT", carte.appliquer, "RIGHT", 6, 0)
	carte.renommer = bouton(carte, "Renommer", 96, action("renommer"))
	carte.renommer:SetPoint("LEFT", carte.maj, "RIGHT", 6, 0)
	carte.supprimer = bouton(carte, "Supprimer", 96, action("supprimer"))
	carte.supprimer:SetPoint("LEFT", carte.renommer, "RIGHT", 6, 0)

	cartes[rang] = carte
	return carte
end

rafraichir = function()
	if not cadrePage then return end
	local photo = P.Photo()
	local etat = P.Etat(photo)
	local liste = P.Liste()
	local actif = ns.Actif("profils")

	-- Le bandeau des exemples, tant qu'ils sont proposés.
	local exemples = P.ExemplesAProposer()
	local y = -64
	if #exemples > 0 and actif then
		bandeau:Show()
		y = y - 50
	else
		bandeau:Hide()
	end

	local marges = ns.FENETRE.marges
	local place = ns.FENETRE.hauteur - marges.haut - marges.bas + y
	local pas = math.max(74, math.min(80, math.floor(place / R.MAX)))
	for rang = 1, R.MAX do
		local carte = cartes[rang]
		local profil = liste[rang]
		if profil then
			carte:ClearAllPoints()
			carte:SetPoint("TOPLEFT", carte.parent, "TOPLEFT", 0, y)
			carte:SetPoint("TOPRIGHT", carte.parent, "TOPRIGHT", 0, y)
			y = y - pas
			carte.nomProfil = profil.nom
			carte.iconePosee = poserIcone(carte.image, profil.icone)
			carte.nom:SetText(profil.nom)
			local differences, ecartes = P.Differences(profil.photo, photo)
			carte.resume:SetText(R.Resume(differences, ecartes))
			local dernier = etat.dernier == profil.nom
			if etat.attente == profil.nom then
				carte.etat:SetText("|cffffaa00attend la fin du combat|r")
			elseif dernier and etat.modifie then
				carte.etat:SetText("|cffffaa00appliqué en dernier, modifié depuis|r")
			elseif dernier and (etat.partiel or 0) > 0 then
				carte.etat:SetText("|cffffaa00appliqué en dernier, en partie|r")
			elseif dernier then
				carte.etat:SetText("|cff40ff40appliqué en dernier|r")
			else
				carte.etat:SetText("")
			end
			if dernier then carte.repere:Show() else carte.repere:Hide() end
			carte.appliquer:SetEnabled(actif)
			carte:Show()
		else
			carte.nomProfil = nil
			carte:Hide()
		end
	end

	if #liste == 0 then
		acces.vide:SetText(actif and "Aucun profil pour l'instant. Règle zant comme tu l'aimes, puis clique sur « Nouveau profil »."
			or "|cffffaa00Les profils sont désactivés (page « Réglages et santé »).|r")
		acces.vide:ClearAllPoints()
		acces.vide:SetPoint("TOPLEFT", acces.gauche, "TOPLEFT", 8, y - 8)
		acces.vide:Show()
	else
		acces.vide:Hide()
	end
	acces.nouveau:SetEnabled(#liste < R.MAX)
	dessinerPanneau(photo, etat)
end

local function creer(cadre)
	cadrePage = cadre
	creerPanneau(cadre)

	local gauche = CreateFrame("Frame", nil, cadre)
	gauche:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, 0)
	gauche:SetPoint("BOTTOMRIGHT", panneau, "BOTTOMLEFT", -16, 0)
	acces.gauche = gauche

	S.Titre(gauche, "Profils", 4, -4, ICONE)
	local accroche = gauche:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	accroche:SetPoint("TOPLEFT", gauche, "TOPLEFT", 6, -36)
	accroche:SetText("Un clic pour passer d'un ensemble de réglages à un autre. Rien ne change sans ton clic.")

	acces.nouveau = bouton(gauche, "Nouveau profil à partir de mes réglages actuels", 330, function() demander("nouveau") end)
	acces.nouveau:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", -4, -2)

	bandeau = CreateFrame("Frame", nil, gauche)
	bandeau:SetPoint("TOPLEFT", gauche, "TOPLEFT", 0, -60)
	bandeau:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", 0, -60)
	bandeau:SetHeight(44)
	S.Panneau(bandeau, 0.45)
	local invite = bandeau:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	invite:SetPoint("LEFT", bandeau, "LEFT", 12, 0)
	invite:SetText("Pour commencer : trois profils d'exemple (Balade, Donjon, Pêche) ?")
	acces.refuser = bouton(bandeau, "Non merci", 96, function()
		P.RefuserExemples()
		if attente and attente.action == "exemples" then attente = nil end
		rafraichir()
	end)
	acces.refuser:SetPoint("RIGHT", bandeau, "RIGHT", -8, 0)
	acces.exemples = bouton(bandeau, "Voir et créer", 120, function() demander("exemples") end)
	acces.exemples:SetPoint("RIGHT", acces.refuser, "LEFT", -6, 0)
	acces.bandeau = bandeau

	for rang = 1, R.MAX do creerCarte(gauche, rang) end

	acces.vide = gauche:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	acces.vide:SetJustifyH("LEFT")

	-- Un profil appliqué à la fin d'un combat, ou par la commande : la page ouverte suit.
	P.Observer(function()
		if cadrePage and cadrePage:IsShown() and ns.PageCourante() and ns.PageCourante().id == "profils" then rafraichir() end
	end)
end

-- En quittant la page : rien ne reste en attente de confirmation.
local function cacher()
	attente = nil
	if panneau then panneau.saisie:ClearFocus() end
end

acces.Rafraichir = function() rafraichir() end
acces.Attente = function() return attente end
acces.Message = function() return message end

ns.Page({
	id = "profils", titre = "Profils", ordre = 895, groupe = "reglages", icone = ICONE,
	creer = creer, afficher = rafraichir, cacher = cacher,
})
