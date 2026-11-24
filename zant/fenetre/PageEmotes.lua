-- zant, page « Émotes » : un interrupteur par déclencheur, rangés par familles sur deux colonnes,
-- puis le ton des propositions, la durée d'affichage, la pause entre deux propositions et un
-- bouton d'essai.
local _, ns = ...

local R = ns.EmotesRegles
local E = ns.Emotes
local S = ns.Style

local lignes = {} -- [id] = { bouton = }
local texteDuree, textePause, texteEtat, selecteurTon

-- Accès pour les essais à blanc.
ns.pageEmotes = { lignes = lignes }

local PAS_LIGNE, PAS_TITRE = 30, 28
local LARGEUR_COLONNE = 500
-- Quelle famille dans quelle colonne (identifiants de R.familles).
local COLONNES = { { "moi", "joueurs" }, { "groupe" } }

local function rafraichir()
	local reglages = E.Reglages()
	for id, ligne in pairs(lignes) do
		ligne.bouton:Regler(reglages.declencheurs[id] == true)
	end
	selecteurTon:Regler(R.Ton(reglages.ton))
	texteDuree:SetText("Durée d'affichage : " .. R.Duree(reglages.duree) .. " s")
	local pause = R.Pause(reglages.pause)
	textePause:SetText("Pause entre deux propositions : " .. (pause == 0 and "aucune" or (pause .. " s")))
	if ns.Actif("emotes") then
		texteEtat:SetText("")
	else
		texteEtat:SetText("|cffffaa00Le module est désactivé (page « Réglages et santé ») : rien ne sera proposé.|r")
	end
end

local function titreDeFamille(cadre, x, y, texte)
	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	titre:SetPoint("TOPLEFT", x, y)
	titre:SetText(texte)
	local trait = cadre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", cadre, "TOPLEFT", x, y - 18)
	trait:SetWidth(LARGEUR_COLONNE - 30)
	trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)
end

local function ligneDeDeclencheur(cadre, x, y, declencheur)
	local id = declencheur.id
	-- L'interrupteur commun (ns.Style.Interrupteur) : vert « Activé », rouge « Désactivé ».
	local bouton = S.Interrupteur(cadre, {
		largeur = 104, hauteur = 24, texteOui = "Activé", texteNon = "Désactivé",
		surClic = function()
			E.ReglerDeclencheur(id, E.Reglages().declencheurs[id] ~= true)
			rafraichir()
		end,
	})
	bouton:SetPoint("TOPLEFT", x, y)

	local nom = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	nom:SetPoint("LEFT", bouton, "RIGHT", 10, 0)
	local texte = declencheur.libelle
	if declencheur.experimental then texte = texte .. " |cffffaa00(expérimental)|r" end
	if declencheur.note then texte = texte .. "  |cff909090" .. declencheur.note .. "|r" end
	nom:SetText(texte)

	lignes[id] = { bouton = bouton }
end

-- Une ligne « texte  [-] [+] » ; rend les deux boutons.
local function reglageParPas(cadre, x, y, surMoins, surPlus)
	local texte = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texte:SetPoint("TOPLEFT", x, y - 5)
	texte:SetWidth(300)
	texte:SetJustifyH("LEFT")
	local moins = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	moins:SetSize(28, 24)
	moins:SetPoint("TOPLEFT", x + 306, y)
	moins:SetText("-")
	moins:SetScript("OnClick", function()
		surMoins()
		rafraichir()
	end)
	local plus = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	plus:SetSize(28, 24)
	plus:SetPoint("LEFT", moins, "RIGHT", 4, 0)
	plus:SetText("+")
	plus:SetScript("OnClick", function()
		surPlus()
		rafraichir()
	end)
	return texte, moins, plus
end

local function creer(cadre)
	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Émotes proposées")

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEtat:SetPoint("LEFT", titre, "RIGHT", 16, 0)

	-- Les déclencheurs, par familles, sur deux colonnes.
	local basDeColonne = {}
	for rang, familles in ipairs(COLONNES) do
		local x, y = 4 + (rang - 1) * LARGEUR_COLONNE, -40
		for _, idFamille in ipairs(familles) do
			for _, famille in ipairs(R.familles) do
				if famille.id == idFamille then
					titreDeFamille(cadre, x, y, famille.titre)
					y = y - PAS_TITRE
					for _, declencheur in ipairs(R.DeLaFamille(idFamille)) do
						ligneDeDeclencheur(cadre, x, y, declencheur)
						y = y - PAS_LIGNE
					end
					y = y - 10
				end
			end
		end
		basDeColonne[rang] = y
	end

	-- Les réglages, sous la colonne de droite.
	local x, y = 4 + LARGEUR_COLONNE, basDeColonne[2] - 6
	titreDeFamille(cadre, x, y, "Réglages")
	y = y - PAS_TITRE

	local texteTon = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texteTon:SetPoint("TOPLEFT", x, y - 5)
	texteTon:SetText("Ton des propositions")
	selecteurTon = S.Selecteur(cadre, {
		choix = R.TONS, largeur = 330, hauteur = 24,
		surChoix = function(valeur)
			E.ReglerTon(valeur)
			rafraichir()
		end,
	})
	selecteurTon:SetPoint("TOPLEFT", x + 150, y)
	y = y - PAS_LIGNE - 4

	local moins, plus, pauseMoins, pausePlus
	texteDuree, moins, plus = reglageParPas(cadre, x, y,
		function() E.ReglerDuree(R.Duree(E.Reglages().duree) - 2) end,
		function() E.ReglerDuree(R.Duree(E.Reglages().duree) + 2) end)
	y = y - PAS_LIGNE
	textePause, pauseMoins, pausePlus = reglageParPas(cadre, x, y,
		function() E.ReglerPause(R.Pause(E.Reglages().pause) - 5) end,
		function() E.ReglerPause(R.Pause(E.Reglages().pause) + 5) end)
	y = y - PAS_LIGNE - 6

	local essayer = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	essayer:SetSize(110, 24)
	essayer:SetPoint("TOPLEFT", x, y)
	essayer:SetText("Essayer")
	essayer:SetScript("OnClick", function() E.Essayer() end)

	local aide = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	aide:SetPoint("LEFT", essayer, "RIGHT", 12, 0)
	aide:SetText("La petite fenêtre se déplace en la faisant glisser.")

	local page = ns.pageEmotes
	page.essayer, page.moins, page.plus, page.pauseMoins, page.pausePlus = essayer, moins, plus, pauseMoins, pausePlus
	page.ton, page.aide = selecteurTon, aide
end

ns.Page({ id = "emotes", titre = "Émotes", ordre = 300, creer = creer, afficher = rafraichir })
