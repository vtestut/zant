-- zant, page « Réglages et santé » : à gauche une ligne par module (icône, nom, état en couleur,
-- description courte, interrupteur) ; à droite le diagnostic, l'autotest et l'arrêt d'urgence.
local _, ns = ...

local S = ns.Style

local LARGEUR_SANTE = 330
local PAS_MAXI, PAS_MINI = 70, 46

local lignesModules = {} -- [id] = { bouton = , etat = , pastille = , description = }
local texteDiag, boutonUrgence

-- Accès pour les essais à blanc.
ns.pageReglages = { lignes = lignesModules }

-- État d'un module : sa couleur en texte, et la même en { r, v, b } pour la pastille.
local COULEURS = { ["actif"] = "|cff40ff40", ["arrêté"] = "|cff999999", ["en erreur"] = "|cffff4040", ["indisponible"] = "|cffffaa00" }
local PASTILLES = { ["actif"] = S.VERT, ["arrêté"] = S.GRIS, ["en erreur"] = S.ROUGE, ["indisponible"] = S.ORANGE }

-- Modules essayés en jeu le 22/11/2026 : l'ancienne mention générale n'a plus lieu d'être. Les
-- réserves précises qu'une description garde (« ... jamais testées en jeu ») ne sont pas touchées.
local TESTES = { peche = true, minimap = true, branchements = true, situations = true }
local MENTION = "Jamais testé en jeu."

-- La description affichée : celle du module, sans la mention périmée.
local function descriptionDe(id)
	local description = ns.modules[id].description or ""
	if TESTES[id] then
		local debut, fin = description:find(MENTION, 1, true)
		if debut then description = description:sub(1, debut - 1) .. description:sub(fin + 1) end
	end
	return (description:gsub("%s+$", ""))
end
ns.pageReglages.Description = descriptionDe

local function rafraichir()
	for id, ligne in pairs(lignesModules) do
		local module = ns.modules[id]
		ligne.bouton:Regler(ns.ModuleVoulu(id) and true or false)
		local texte = (COULEURS[module.etat] or "") .. module.etat .. "|r"
		if module.raison then texte = texte .. " — " .. module.raison end
		local doublons = ns.Doublons(id)
		if #doublons > 0 then
			texte = texte .. " — |cffffaa00ancien addon encore chargé : " .. table.concat(doublons, ", ") .. "|r"
		end
		if ZantDB.arret then texte = texte .. " — arrêt d'urgence" end
		ligne.etat:SetText(texte)
		local couleur = PASTILLES[module.etat] or S.GRIS
		ligne.pastille:SetColorTexture(couleur[1], couleur[2], couleur[3], 1)
	end
	local apparence = ns.pageReglages.apparence
	if apparence then
		apparence.fond:Regler(S.Apparence("fond"))
		apparence.animations:Regler(S.Apparence("animations"))
		apparence.sons:Regler(S.Apparence("sons"))
	end
	if boutonUrgence then boutonUrgence:SetText(ZantDB.arret and "Relancer les modules" or "Arrêt d'urgence") end
	if texteDiag then texteDiag:SetText(table.concat(ns.Diagnostic(true), "\n")) end
end

-- La description entière dans une infobulle, au survol de la ligne (elle est coupée à deux ou
-- trois lignes dans la page). GameTooltip : employé ainsi par Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua:350
-- et PaperDollFrame.lua:1285 ; facultatif ici.
local function montrerInfobulle(cadre, titre, description)
	local infobulle = ns.Resoudre("GameTooltip")
	if type(infobulle) ~= "table" or description == "" then return end
	infobulle:SetOwner(cadre, "ANCHOR_RIGHT")
	infobulle:SetText(titre)
	infobulle:AddLine(description, 1, 1, 1, true)
	infobulle:Show()
end

local function cacherInfobulle()
	local infobulle = ns.Resoudre("GameTooltip")
	if type(infobulle) == "table" then infobulle:Hide() end
end

local function creerLigne(parent, id, y, pas, rang)
	local module = ns.modules[id]
	local description = descriptionDe(id)

	local cadre = CreateFrame("Frame", nil, parent)
	cadre:SetPoint("TOPLEFT", parent, "TOPLEFT", 0, y)
	cadre:SetPoint("TOPRIGHT", parent, "TOPRIGHT", 0, y)
	cadre:SetHeight(pas - 2)
	if rang % 2 == 1 then S.Panneau(cadre, 0.22) end
	cadre:EnableMouse(true)
	cadre:SetScript("OnEnter", function(self) montrerInfobulle(self, module.titre, description) end)
	cadre:SetScript("OnLeave", cacherInfobulle)

	local icone = cadre:CreateTexture(nil, "ARTWORK")
	icone:SetSize(30, 30)
	icone:SetPoint("LEFT", cadre, "LEFT", 8, 0)
	S.Icone(icone, module.icone or S.ICONES[id])

	-- L'interrupteur commun (ns.Style.Interrupteur) : vert « Activé », rouge « Désactivé ». Il dit
	-- ce qui est voulu ; l'état réel du module est écrit à côté.
	local bouton = S.Interrupteur(cadre, {
		largeur = 108, hauteur = 24, texteOui = "Activé", texteNon = "Désactivé",
		surClic = function()
			ns.ReglerModule(id, not ns.ModuleVoulu(id))
			rafraichir()
		end,
	})
	bouton:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -5)

	local nom = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	nom:SetPoint("TOPLEFT", cadre, "TOPLEFT", 48, -7)
	nom:SetWidth(208)
	nom:SetJustifyH("LEFT")
	nom:SetWordWrap(false)
	nom:SetText(module.titre)

	local pastille = cadre:CreateTexture(nil, "ARTWORK")
	pastille:SetSize(8, 8)
	pastille:SetPoint("TOPLEFT", cadre, "TOPLEFT", 262, -10)

	local etat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	etat:SetPoint("TOPLEFT", cadre, "TOPLEFT", 276, -8)
	etat:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -122, -8)
	etat:SetJustifyH("LEFT")
	etat:SetWordWrap(false)

	local texte = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texte:SetPoint("TOPLEFT", cadre, "TOPLEFT", 48, -26)
	texte:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -122, -26)
	texte:SetHeight(pas - 34)
	texte:SetMaxLines(math.max(1, math.floor((pas - 34) / 11)))
	texte:SetJustifyH("LEFT")
	texte:SetJustifyV("TOP")
	texte:SetTextColor(0.8, 0.8, 0.8)
	texte:SetText(description)

	lignesModules[id] = { bouton = bouton, etat = etat, pastille = pastille, description = texte, cadre = cadre }
end

-- Le bloc « Apparence », en bas de la colonne de droite : le fond des pages, les animations, les
-- sons de la fenêtre. Les valeurs sont dans ZantDB.fenetre, lues et écrites par ns.Style.
local HAUTEUR_APPARENCE = 172

local function creerApparence(parent)
	local bloc = CreateFrame("Frame", nil, parent)
	bloc:SetPoint("BOTTOMLEFT", parent, "BOTTOMLEFT", 0, 0)
	bloc:SetPoint("BOTTOMRIGHT", parent, "BOTTOMRIGHT", 0, 0)
	bloc:SetHeight(HAUTEUR_APPARENCE)
	S.Titre(bloc, "Apparence", 12, -4, S.ICONES.accueil)

	local function ligne(texte, y, controle)
		local nom = bloc:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		nom:SetPoint("TOPLEFT", bloc, "TOPLEFT", 14, y - 6)
		nom:SetJustifyH("LEFT")
		nom:SetText(texte)
		controle:SetPoint("TOPRIGHT", bloc, "TOPRIGHT", -12, y)
		return controle
	end
	local function interrupteur(cle)
		return S.Interrupteur(bloc, {
			largeur = 96, hauteur = 24,
			surClic = function()
				S.ReglerApparence(cle, not S.Apparence(cle))
				rafraichir()
			end,
		})
	end

	local apparence = {}
	apparence.fond = ligne("Fond des pages", -38, S.Selecteur(bloc, {
		choix = { { valeur = "classe", texte = "Ma classe" }, { valeur = "zone", texte = "Ma zone" }, { valeur = "aucun", texte = "Aucun" } },
		largeur = 210, hauteur = 24,
		surChoix = function(valeur)
			S.ReglerApparence("fond", valeur)
			rafraichir()
		end,
	}))
	apparence.animations = ligne("Animations (fondus)", -70, interrupteur("animations"))
	apparence.sons = ligne("Sons de la fenêtre", -102, interrupteur("sons"))

	local aide = bloc:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("TOPLEFT", bloc, "TOPLEFT", 14, -134)
	aide:SetPoint("TOPRIGHT", bloc, "TOPRIGHT", -12, -134)
	aide:SetJustifyH("LEFT")
	aide:SetText("Le fond est une image du jeu, assombrie : ta classe, ou la carte de la zone où tu es.")
	ns.pageReglages.apparence = apparence
end

local function creer(cadre)
	-- À droite, de largeur fixe : la santé. À gauche, le reste : les modules.
	local sante = CreateFrame("Frame", nil, cadre)
	sante:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, 0)
	sante:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", 0, 0)
	sante:SetWidth(LARGEUR_SANTE)
	local gauche = CreateFrame("Frame", nil, cadre)
	gauche:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, 0)
	gauche:SetPoint("BOTTOMRIGHT", sante, "BOTTOMLEFT", -20, 0)

	S.Titre(gauche, "Modules", 4, -4, S.ICONES.reglages)
	local aide = gauche:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("TOPRIGHT", gauche, "TOPRIGHT", -6, -10)
	aide:SetText("Survole une ligne pour lire la description entière.")

	-- Le pas se resserre s'il y a beaucoup de modules, pour que tout tienne dans la page.
	local marges = ns.FENETRE.marges
	local place = ns.FENETRE.hauteur - marges.haut - marges.bas - 44
	local pas = math.max(PAS_MINI, math.min(PAS_MAXI, math.floor(place / math.max(#ns.ordreModules, 1))))
	local y = -38
	for rang, id in ipairs(ns.ordreModules) do
		creerLigne(gauche, id, y, pas, rang)
		y = y - pas
	end

	S.Panneau(sante, 0.3)
	S.Titre(sante, "Santé", 12, -10, S.ICONES.durabilite)

	local autotest = CreateFrame("Button", nil, sante, "UIPanelButtonTemplate")
	autotest:SetSize(150, 24)
	autotest:SetPoint("TOPLEFT", sante, "TOPLEFT", 12, -46)
	autotest:SetText("Lancer l'autotest")
	autotest:SetScript("OnClick", function()
		ns.Autotest()
		rafraichir()
	end)

	boutonUrgence = CreateFrame("Button", nil, sante, "UIPanelButtonTemplate")
	boutonUrgence:SetSize(150, 24)
	boutonUrgence:SetPoint("LEFT", autotest, "RIGHT", 6, 0)
	boutonUrgence:SetScript("OnClick", function()
		ns.Arret(not ZantDB.arret)
		rafraichir()
	end)
	ns.pageReglages.urgence = boutonUrgence

	local explication = sante:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	explication:SetPoint("TOPLEFT", sante, "TOPLEFT", 14, -78)
	explication:SetPoint("TOPRIGHT", sante, "TOPRIGHT", -12, -78)
	explication:SetJustifyH("LEFT")
	explication:SetText("L'autotest vérifie que le jeu fournit tout ce dont zant dépend. L'arrêt d'urgence coupe tous les modules et rend les réglages du jeu.")

	texteDiag = sante:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteDiag:SetPoint("TOPLEFT", sante, "TOPLEFT", 14, -124)
	texteDiag:SetPoint("BOTTOMRIGHT", sante, "BOTTOMRIGHT", -12, HAUTEUR_APPARENCE + 10)
	texteDiag:SetJustifyH("LEFT")
	texteDiag:SetJustifyV("TOP")
	ns.pageReglages.diag = texteDiag

	creerApparence(sante)
end

ns.Page({ id = "reglages", titre = "Réglages et santé", ordre = 900, creer = creer, afficher = rafraichir })
