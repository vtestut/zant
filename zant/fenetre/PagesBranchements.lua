-- zant, pages « Donjons et raids », « Équipement », « Quêtes et objectifs », « Tri des objets »,
-- « Recherche de groupe » : une par activité (la liste est dans modules/BranchementsFiches.lua).
-- Chacune loge la fenêtre d'un addon gardé (voir modules/Branchements.lua). En haut, une barre
-- fine : onglets s'il y a plusieurs addons, niveau de branchement (un sélecteur à trois positions), état.
-- En dessous, la zone où la fenêtre est collée (elle la remplit, et suit sa taille). Une fenêtre
-- mise « à côté » y reste quand on change d'onglet ou de page, pendant qu'une autre est collée.
-- Module désactivé : la page l'explique et offre quand même le bouton d'ouverture.
local _, ns = ...

local F = ns.BranchementsFiches
local B = ns.Branchements

local MODULE = "branchements"
local ORANGE = "|cffffaa00"

-- Accès pour les essais à blanc : [id de page] = { onglets = { [id de fiche] = bouton }, niveau (sélecteur), action, etat, aide, zone }
ns.pagesBranchements = {}

local function declarer(definition)
	local acces = { onglets = {} }
	ns.pagesBranchements[definition.id] = acces

	local page                       -- la définition donnée à ns.Page
	local courant = definition.fiches[1] -- la fiche affichée
	local zone, texteEtat, texteAide, choixNiveau, boutonAction
	local geste = "basculer" -- ce que fait le bouton d'action : "basculer", "montrer" ou "ranger"

	local function rafraichir()
		local fiche = F.parId[courant]
		for id, bouton in pairs(acces.onglets) do
			if id == courant then bouton:LockHighlight() else bouton:UnlockHighlight() end
		end
		local actif = ns.Actif(MODULE)
		local etat = ns.BranchementsEtat()[courant]
		local repli = etat.raison and (" — repli : " .. etat.raison) or ""
		local texte
		local aide, action, actionPossible = "", "Ouvrir ou fermer", true
		geste = "basculer"

		if etat.niveau == "aucun" then
			texte = ORANGE .. fiche.titre .. " : " .. tostring(etat.raison) .. ".|r"
			aide = "Rien à ouvrir pour l'instant."
			actionPossible = false
		elseif not actif then
			texte = ORANGE .. "Module désactivé.|r Pour loger " .. fiche.titre ..
				" ici : active « Fenêtres des autres addons » dans la page « Réglages et santé »."
			aide = "En attendant, le bouton « Ouvrir ou fermer » ouvre " .. fiche.titre .. " dans sa propre fenêtre."
		elseif B.Loge(courant) then
			if not B.EstOuvert(courant) then
				texte = ORANGE .. fiche.titre .. " : fermée.|r « Rouvrir » la remet en place."
				aide = fiche.titre .. " a été fermée."
				action, geste = "Rouvrir", "montrer"
			elseif B.Loge(courant) == "cote" then
				texte = fiche.titre .. " : " .. F.LIBELLES[etat.niveau] .. repli .. "."
				aide = fiche.titre .. " reste à côté de zant quand tu changes d'onglet ou de page.\n« Ranger » la referme et la remet à sa place."
				action, geste = "Ranger", "ranger"
			else
				texte = fiche.titre .. " : " .. F.LIBELLES[etat.niveau] .. repli .. "."
				action, geste = "Recoller", "montrer"
			end
		elseif etat.niveau ~= "bouton" then
			-- Rangée par son bouton « Ranger » : elle reviendra par « Rouvrir » ou au prochain affichage.
			texte = fiche.titre .. " : rangée."
			aide = "« Rouvrir » remet " .. fiche.titre .. " " .. (B.NiveauVoulu(courant) == "cote" and "à côté de zant." or "ici.")
			action, geste = "Rouvrir", "montrer"
		else
			texte = fiche.titre .. " : " .. F.LIBELLES[etat.niveau] .. repli .. "."
			aide = "zant ouvre " .. fiche.titre .. " dans sa propre fenêtre, sans la déplacer."
		end

		texteEtat:SetText(texte)
		texteAide:SetText(aide)
		boutonAction:SetText(action)
		boutonAction:SetEnabled(actionPossible)
		choixNiveau:Regler(B.NiveauVoulu(courant))
		choixNiveau:Activer(actif)
	end

	-- Appelée à chaque affichage de la page, et quand la fenêtre zant se rouvre.
	local function afficher()
		local fenetre = ns.Fenetre()
		-- Fenêtre zant pas encore à l'écran (premier affichage) : on attendra son OnShow.
		if ns.Actif(MODULE) and fenetre and fenetre:IsShown() and not B.Loge(courant) then
			B.Montrer(courant, zone)
		end
		rafraichir()
	end

	local function choisir(id)
		if id == courant then return end
		B.Quitter(courant)
		courant = id
		B.Reglages().onglets[definition.id] = id
		afficher()
	end

	local function creer(cadre)
		-- L'onglet de la dernière fois.
		local memoire = B.Reglages().onglets[definition.id]
		for _, id in ipairs(definition.fiches) do
			if id == memoire then courant = id end
		end

		-- Ligne du haut, à gauche : les onglets, ou le nom de l'addon s'il est seul.
		if #definition.fiches > 1 then
			local precedent
			for _, id in ipairs(definition.fiches) do
				local onglet = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
				onglet:SetSize(140, 22) -- « Forever Companion » ne tient pas dans 120
				if precedent then
					onglet:SetPoint("LEFT", precedent, "RIGHT", 4, 0)
				else
					onglet:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -2)
				end
				onglet:SetText(F.parId[id].titre)
				onglet:SetScript("OnClick", function() choisir(id) end)
				acces.onglets[id] = onglet
				precedent = onglet
			end
		else
			local nom = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
			nom:SetPoint("TOPLEFT", cadre, "TOPLEFT", 2, -7)
			nom:SetText(F.parId[courant].titre)
		end

		-- Ligne du haut, à droite : l'action et le niveau.
		boutonAction = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
		boutonAction:SetSize(130, 22)
		boutonAction:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, -2)
		boutonAction:SetScript("OnClick", function()
			if ns.Actif(MODULE) and geste == "ranger" then
				B.Ranger(courant)
			elseif ns.Actif(MODULE) and geste == "montrer" then
				-- Rouvrir ou recoller : on range, puis on reloge proprement.
				B.Montrer(courant, zone)
			else
				local ok, raison = B.Basculer(courant)
				if not ok then ns.Dire(F.parId[courant].titre .. " : " .. tostring(raison) .. ".") end
			end
			rafraichir()
		end)

		-- Le niveau voulu : les trois positions côte à côte (sélecteur commun, ns.Style.Selecteur).
		local niveaux = {}
		for i, niveau in ipairs(F.NIVEAUX) do niveaux[i] = { valeur = niveau, texte = F.COURTS[niveau] } end
		choixNiveau = ns.Style.Selecteur(cadre, {
			choix = niveaux, largeur = 216, hauteur = 22,
			surChoix = function(niveau)
				if not ns.Actif(MODULE) or niveau == B.NiveauVoulu(courant) then return end
				B.ReglerNiveau(courant, niveau)
				B.Ranger(courant)
				afficher()
			end,
		})
		choixNiveau:SetPoint("RIGHT", boutonAction, "LEFT", -4, 0)
		local libelleNiveau = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		libelleNiveau:SetPoint("RIGHT", choixNiveau, "LEFT", -6, 0)
		libelleNiveau:SetText("Niveau voulu :")

		-- Deuxième ligne : l'état.
		texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		texteEtat:SetPoint("TOPLEFT", cadre, "TOPLEFT", 2, -30)
		texteEtat:SetPoint("RIGHT", cadre, "RIGHT", -2, 0)
		texteEtat:SetJustifyH("LEFT")

		-- La zone : tout le reste de la page.
		zone = CreateFrame("Frame", nil, cadre)
		zone:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -F.HAUTEUR_BARRE)
		zone:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", 0, 0)
		-- La fenêtre zant change de taille : la fenêtre collée est recalculée pour remplir la zone.
		zone:SetScript("OnSizeChanged", function()
			if ns.Actif(MODULE) and B.Loge(courant) == "colle" then B.Recoller(courant) end
		end)

		-- Visible quand rien n'est collé (une fenêtre collée passe devant).
		texteAide = zone:CreateFontString(nil, "OVERLAY", "GameFontNormal")
		texteAide:SetPoint("CENTER", zone, "CENTER", 0, 0)

		acces.niveau, acces.action, acces.etat, acces.aide, acces.zone = choixNiveau, boutonAction, texteEtat, texteAide, zone
	end

	page = {
		id = definition.id, titre = definition.titre, ordre = definition.ordre, icone = definition.icone,
		groupe = definition.groupe,
		creer = creer, afficher = afficher,
		-- On quitte la page : une fenêtre collée est cachée et remise comme avant, une fenêtre à
		-- côté reste. La fermeture de zant, elle, rend tout (crochet posé par le moteur).
		cacher = function() B.Quitter(courant) end,
	}
	ns.Page(page)

	-- Le moteur prévient quand l'état change (fenêtre fermée par sa croix, module coupé...).
	B.Ecouter(function()
		if page.cadre and ns.PageCourante() == page then rafraichir() end
	end)
end

for _, definition in ipairs(F.pages) do declarer(definition) end
