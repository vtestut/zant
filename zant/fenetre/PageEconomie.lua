-- zant, page « Économie » : les sessions de jeu d'après la chronique (durée, or, or par heure,
-- expérience), les totaux, et l'état de la source des prix (Forever Companion).
-- Lecture seule, sans aucun bouton : la page se remplit toute seule à partir de la chronique.
-- En haut, trois cartes mettent en valeur la fortune, la session en cours et la semaine.
-- Tous les calculs sont dans modules/EconomieCalculs.lua.
local _, ns = ...

local C = ns.EconomieCalculs
local S = ns.Style

local SESSIONS = 10             -- sessions terminées affichées
local RANGEES = SESSIONS + 1    -- plus la session en cours, en tête
local OBJET_ESSAI = 2589        -- un objet quelconque (étoffe de lin), pour essayer la fonction de prix
-- Colonnes : { titre, x, largeur, alignement }
local COLONNES = {
	{ "Début", 30, 250, "LEFT" },
	{ "Durée", 290, 100, "RIGHT" },
	{ "Or", 400, 200, "RIGHT" },
	{ "Or par heure", 610, 200, "RIGHT" },
	{ "Expérience", 820, 200, "RIGHT" },
}
local LARGEUR_TABLEAU = 1024
local PAS = 24
-- La carte « Fortune » montre sa pièce à 40 : le petit atlas « coin-gold » de S.ICONES.economie,
-- fait pour une ligne de texte, y était étiré et flou (constaté en jeu le 23/11/2026). À la place,
-- la pile de pièces d'or, icône de 64 que le jeu montre lui-même à 38
-- (Blizzard_FrameXML/Mainline/AlertFrameSystems.xml:867-868, chargé sur ce client).
local ICONE_OR = "Interface\\Icons\\INV_Misc_Coin_02"
-- Cartes du haut : { id, titre, icône }
local CARTES = {
	{ "fortune", "Fortune", ICONE_OR },
	{ "session", "Cette session", S.ICONES.session },
	{ "semaine", "7 derniers jours", S.ICONES.chronique },
}

local rangees = {} -- [i] = { 5 textes }
local reperes = {} -- [i] = l'icône « en cours » de la rangée
local cartes = {}  -- [id] = { valeur = , detail = }
local totaux = {}  -- [1] = 7 jours, [2] = depuis le début
local textePrix, texteEtat, textePerso

-- Accès pour les essais à blanc.
ns.pageEconomie = { rangees = rangees, totaux = totaux, cartes = cartes, reperes = reperes }
-- (`etat`, le texte d'aide du bas, s'y ajoute à la création de la page.)

local function nombre(valeur)
	-- Le test de secret d'abord : comparer une valeur secrète, même à nil, peut lever une erreur.
	if issecretvalue(valeur) or type(valeur) ~= "number" then return nil end
	return valeur
end

-- Forever Companion : `ForeverCompanion:GetItemPrice(itemID)` renvoie prix, source, date
-- (ForeverCompanion/Auction.lua:186 ; la globale est créée dans Core.lua:5). Fonction non
-- publique : existence testée, appel protégé. On ne s'en sert ici que pour dire si elle répond.
local function etatPrix()
	if not C_AddOns.IsAddOnLoaded("ForeverCompanion") then
		return "Forever Companion n'est pas chargé — prix disponibles : non", false
	end
	local addon = ns.Resoudre("ForeverCompanion")
	if type(addon) ~= "table" or type(addon.GetItemPrice) ~= "function" then
		return "Forever Companion est chargé, mais sa fonction de prix est introuvable — prix disponibles : non", false
	end
	local ok, erreur = pcall(addon.GetItemPrice, addon, OBJET_ESSAI)
	if not ok then
		ns.Debug("économie : ForeverCompanion:GetItemPrice a échoué : " .. tostring(erreur))
		return "Forever Companion est chargé, mais sa fonction de prix a échoué — prix disponibles : non", false
	end
	return "Forever Companion est chargé et sa fonction de prix répond — prix disponibles : oui", true
end
ns.pageEconomie.EtatPrix = etatPrix

-- `rythme` : l'or par heure à écrire, ou nil pour « — » (une session trop courte n'en a pas).
local function ecrire(cellules, debut, bilan, rythme)
	cellules[1]:SetText(debut)
	cellules[2]:SetText(bilan.duree and C.Duree(bilan.duree) or "inconnue")
	cellules[3]:SetText(bilan.cuivre and S.Or(bilan.cuivre, true) or "—")
	cellules[4]:SetText(rythme and S.Or(rythme, true) or "—")
	cellules[5]:SetText(C.Experience(bilan.xp, bilan.niveaux))
end

local function vider(cellules)
	for _, cellule in ipairs(cellules) do cellule:SetText("") end
end

local function pluriel(n, mot) return ("%d %s%s"):format(n, mot, n > 1 and "s" or "") end

-- Les trois cartes : ce qu'on possède, ce que la session rapporte, ce que la semaine a rapporté.
local function remplirCartes(bilans, semaine)
	local cuivre = nombre(GetMoney())
	cartes.fortune.valeur:SetText(cuivre and S.Or(cuivre) or "inconnue")
	local nom = S.NomComplet("player")
	cartes.fortune.detail:SetText(nom and ("sur " .. nom) or "sur ce personnage")

	local bilan = bilans[#bilans]
	if bilan and bilan.enCours then
		cartes.session.valeur:SetText(bilan.cuivre and S.Or(bilan.cuivre, true) or "or inconnu")
		local detail = "en " .. C.Duree(bilan.duree)
		local rythme = C.RythmeParlant(bilan)
		if rythme then detail = detail .. " — " .. S.Or(rythme, true) .. " par heure" end
		cartes.session.detail:SetText(detail)
	else
		cartes.session.valeur:SetText("—")
		cartes.session.detail:SetText("pas de session en cours")
	end

	if semaine.sessions > 0 then
		cartes.semaine.valeur:SetText(S.Or(semaine.cuivre, true))
		cartes.semaine.detail:SetText(pluriel(semaine.sessions, "session") .. ", " .. C.Duree(semaine.duree) .. " de jeu")
	else
		cartes.semaine.valeur:SetText("—")
		cartes.semaine.detail:SetText("aucune session cette semaine")
	end
end

local function rafraichir()
	local prix, disponibles = etatPrix()
	textePrix:SetText((disponibles and "|cff50e050" or "|cffffaa00") .. "Source des prix :|r " .. prix)

	local donnees = ZantCharDB.chronique
	if type(donnees) ~= "table" then donnees = nil end
	local actif = ns.Actif("chronique")
	local maintenant = nombre(GetServerTime())
	local releve
	if actif then
		releve = { t = maintenant, cuivre = nombre(GetMoney()), niveau = nombre(UnitLevel("player")), xp = nombre(UnitXP("player")) }
	end
	local bilans = C.Bilans(donnees and donnees.sessions, releve)

	local recents = C.Derniers(bilans, RANGEES)
	-- Sans session en cours, on ne montre que les sessions terminées prévues.
	if recents[1] and not recents[1].enCours then recents[RANGEES] = nil end
	for i = 1, RANGEES do
		local bilan = recents[i]
		if bilan then
			local debut = bilan.t and date("%d/%m/%Y %H:%M", bilan.t) or "date inconnue"
			if bilan.enCours then
				debut = debut .. " (en cours)"
			elseif bilan.interrompue then
				debut = debut .. " (interrompue)"
			elseif bilan.douteuse then
				debut = debut .. " (fin non relevée)"
			end
			ecrire(rangees[i], debut, bilan, C.RythmeParlant(bilan))
		else
			vider(rangees[i])
		end
		if bilan and bilan.enCours then reperes[i]:Show() else reperes[i]:Hide() end
	end

	local semaine = C.Totaux(bilans, maintenant and (maintenant - C.SEMAINE) or math.huge)
	local tout = C.Totaux(bilans)
	for i, total in ipairs({ semaine, tout }) do
		local debut = (i == 1 and "7 derniers jours" or "Depuis le début")
			.. (" (%d session%s)"):format(total.sessions, total.sessions > 1 and "s" or "")
		if total.sessions == 0 then
			vider(totaux[i])
			totaux[i][1]:SetText(debut)
		else
			-- Une session où un niveau a été pris n'a pas d'XP comparable : la somme serait
			-- incomplète. On n'annonce alors que les niveaux.
			if total.niveaux > 0 then total.xp = nil end
			ecrire(totaux[i], debut, total, total.parHeure)
		end
	end
	remplirCartes(bilans, semaine)

	-- De qui parle la page : les sessions sont enregistrées par personnage, pas pour tout le compte.
	local nom = S.NomComplet("player")
	textePerso:SetText((nom and ("Personnage : |cffffffff" .. nom .. "|r. ") or "")
		.. "Chaque personnage a ses propres sessions : seules les siennes sont comptées ici.")

	if not actif then
		texteEtat:SetText("|cffffaa00Le module Chronique est désactivé (page « Réglages et santé ») : aucune session n'est enregistrée en ce moment.|r")
	elseif #bilans == 0 then
		texteEtat:SetText("Aucune session enregistrée pour l'instant.")
	else
		texteEtat:SetText("Or : ce que le personnage possède à la fin de la session, moins ce qu'il avait au début (un achat ou une réparation le fait baisser). Un /reload ne coupe pas une session. Or par heure : affiché à partir de 15 minutes de session (avant, le rythme tromperait). « Interrompue » ou « fin non relevée » : la fin n'a pas été notée, la session n'entre pas dans les totaux d'or.")
	end
end

local function creerRangee(cadre, y, police)
	local cellules = {}
	for i, colonne in ipairs(COLONNES) do
		local cellule = cadre:CreateFontString(nil, "OVERLAY", police)
		cellule:SetPoint("TOPLEFT", colonne[2], y)
		cellule:SetWidth(colonne[3])
		cellule:SetJustifyH(colonne[4])
		cellule:SetWordWrap(false)
		cellules[i] = cellule
	end
	return cellules
end

-- Une bande derrière une rangée du tableau.
local function bande(cadre, y, alpha)
	local texture = cadre:CreateTexture(nil, "BACKGROUND")
	texture:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, y + 5)
	texture:SetSize(LARGEUR_TABLEAU, PAS)
	texture:SetColorTexture(1, 1, 1, alpha)
	return texture
end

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
		icone:SetSize(40, 40)
		icone:SetPoint("LEFT", carte, "LEFT", 14, 0)
		local posee = S.Icone(icone, definition[3])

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

local function creer(cadre)
	S.Titre(cadre, "Économie", 4, -4, S.ICONES.economie)
	local aide = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -10)
	aide:SetText("Page d'information : elle se remplit toute seule d'après la chronique. Rien à régler ici.")

	creerCartes(cadre, -42)

	S.Titre(cadre, "Sessions", 4, -144, S.ICONES.session)
	textePerso = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	textePerso:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -150)
	textePerso:SetJustifyH("RIGHT")
	local y = -180
	local entetes = creerRangee(cadre, y, "GameFontNormal")
	for i, colonne in ipairs(COLONNES) do entetes[i]:SetText(colonne[1]) end
	y = y - PAS - 2
	for i = 1, RANGEES do
		if i % 2 == 1 then bande(cadre, y, 0.04) end
		rangees[i] = creerRangee(cadre, y, "GameFontHighlight")
		local repere = cadre:CreateTexture(nil, "ARTWORK")
		repere:SetSize(16, 16)
		repere:SetPoint("TOPLEFT", cadre, "TOPLEFT", 8, y + 1)
		S.Icone(repere, S.ICONES.session)
		repere:Hide()
		reperes[i] = repere
		y = y - PAS
	end

	S.Titre(cadre, "Totaux", 4, y - 14, S.ICONES.economie)
	y = y - 50
	for i = 1, 2 do
		local fond = bande(cadre, y, 0.07)
		fond:SetVertexColor(S.OR[1], S.OR[2], S.OR[3])
		totaux[i] = creerRangee(cadre, y, "GameFontNormal")
		y = y - PAS
	end

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEtat:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4, y - 14)
	texteEtat:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, y - 14)
	texteEtat:SetJustifyH("LEFT")
	ns.pageEconomie.etat = texteEtat

	textePrix = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	-- Sous le texte d'état, qui peut tenir sur plusieurs lignes.
	textePrix:SetPoint("TOPLEFT", texteEtat, "BOTTOMLEFT", 0, -8)
	textePrix:SetPoint("TOPRIGHT", texteEtat, "BOTTOMRIGHT", 0, -8)
	textePrix:SetJustifyH("LEFT")
end

ns.Page({ id = "economie", titre = "Économie", ordre = 250, creer = creer, afficher = rafraichir })
