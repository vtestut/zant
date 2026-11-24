-- zant, page « Pêche » : l'état (sort, canne, touche de pêche), l'arme retenue (à corriger à la
-- main au besoin) et la touche qui la reprend, les options, les statistiques et l'état du relevé
-- de diagnostic.
-- Aucun bouton sécurisé ici : celui qui lance la ligne vit à part, sur UIParent (Peche.lua).
local _, ns = ...

local R = ns.PecheRegles
local P = ns.Peche
local S = ns.Style

local OUI, NON, ATTENTION = "|cff40ff40", "|cffff4040", "|cffffaa00"
-- Les libellés des deux liaisons, tels qu'ils sont écrits dans les raccourcis du jeu (Noyau.lua).
local LIGNE_PECHE, LIGNE_ARME = "Pêche : équiper la canne, lancer, relever", "Pêche : reprendre mon arme"

local texteEtat, texteDelai, texteSon, texteStats, texteDiagnostic, texteArmeAide, texteArmeMessage
local boutons = {} -- [option] = interrupteur
local mains = {}   -- droite, gauche : { icone = texture, texte = fontstring }

-- Accès pour les essais à blanc.
ns.pagePeche = { boutons = boutons, mains = mains }

local function ligne(ok, texteOui, texteNon)
	return ok and (OUI .. texteOui .. "|r") or (NON .. texteNon .. "|r")
end

-- Une main retenue : son icône et son nom, ou un texte seul.
local function montrerMain(main, fiche, libelle, sinon)
	if fiche then
		S.Icone(main.icone, fiche.icone)
		main.icone:Show()
		main.texte:SetText(libelle .. " : |cffffffff" .. fiche.nom .. "|r")
	else
		main.icone:Hide()
		main.texte:SetText(sinon)
	end
end

local function rafraichirArme(etat, reglages)
	if etat.retenue then
		montrerMain(mains.droite, etat.ficheDroite, "Main droite", "Main droite : rien")
		montrerMain(mains.gauche, etat.ficheGauche, "Main gauche", "Main gauche : rien")
	else
		montrerMain(mains.droite, nil, nil, "Aucune arme retenue pour l'instant.")
		montrerMain(mains.gauche, nil, nil, "")
	end
	-- La touche liée à « Pêche : reprendre mon arme » (deuxième liaison de la catégorie zant).
	local touche
	if #etat.touchesArme > 0 then
		touche = OUI .. "Touche pour la reprendre : " .. table.concat(etat.touchesArme, " ou ") .. ".|r"
	else
		touche = NON .. "Aucune touche pour la reprendre.|r Pour en choisir une : Échap, Options, Raccourcis clavier, catégorie « zant », ligne « " .. LIGNE_ARME .. " »."
	end
	if not reglages.equiper then
		texteArmeAide:SetText(ATTENTION .. "Option « Canne et arme » désactivée : la touche « reprendre mon arme » ne fait rien et l'arme n'est plus suivie.|r")
	else
		texteArmeAide:SetText("C'est la dernière arme que vous aviez en main : elle est retenue toute seule à chaque changement d'équipement. " .. touche)
	end
end

local function rafraichir()
	local etat = P.Etat()
	local reglages = P.Reglages()
	local lignes = {}

	if etat.module == "actif" then
		lignes[#lignes + 1] = OUI .. "Module activé.|r"
	elseif etat.module == "indisponible" then
		lignes[#lignes + 1] = ATTENTION .. "Module indisponible : " .. tostring(etat.raison) .. ".|r"
	else
		lignes[#lignes + 1] = ATTENTION .. "Le module est désactivé (page « Réglages et santé ») : la touche ne fait rien.|r"
	end
	lignes[#lignes + 1] = ligne(etat.rang ~= nil, "Sort Pêche connu.", "Sort Pêche inconnu : à apprendre chez un maître pêcheur.")
	if etat.canne then
		lignes[#lignes + 1] = OUI .. "Canne à pêche en main.|r"
	elseif reglages.equiper then
		lignes[#lignes + 1] = "Pas de canne en main : le premier appui de la touche l'équipe, le suivant lance."
	else
		lignes[#lignes + 1] = NON .. "Pas de canne à pêche en main : à équiper avant de lancer.|r"
	end
	if #etat.touches > 0 then
		lignes[#lignes + 1] = OUI .. "Touche de pêche : " .. table.concat(etat.touches, " ou ") .. ".|r"
	else
		lignes[#lignes + 1] = NON .. "Aucune touche de pêche.|r Pour en choisir une : Échap, Options, Raccourcis clavier, catégorie « zant », ligne « " .. LIGNE_PECHE .. " »."
	end
	if etat.canalisation then
		lignes[#lignes + 1] = "Ligne à l'eau : la touche relève."
	elseif etat.mode then
		lignes[#lignes + 1] = "Mode pêche en cours : son et ciblage réglés, rendus après " .. R.Delai(reglages.delai) .. " s sans pêcher."
	end
	texteEtat:SetText(table.concat(lignes, "\n"))

	rafraichirArme(etat, reglages)

	boutons.son:Regler(reglages.son and true or false)
	boutons.ramassage:Regler(reglages.ramassage and true or false)
	boutons.equiper:Regler(reglages.equiper and true or false)
	texteDelai:SetText("Fin du mode pêche après " .. R.Delai(reglages.delai) .. " s sans pêcher")
	texteSon:SetText("Le son redevient normal quand vous n'avez plus pêché depuis " .. R.Delai(reglages.delai) ..
		" secondes (durée réglable avec - et +).\nIl revient tout de suite si vous reprenez votre arme avec sa touche, en combat, ou si le module est coupé.")
	texteStats:SetText(
		"Cette session : " .. R.Pluriel(etat.lancers, "lancer") .. ", " .. R.Pluriel(etat.prises, "prise") .. ".\n" ..
		"Ce personnage, en tout : " .. R.Pluriel(etat.totalLancers, "lancer") .. ", " .. R.Pluriel(etat.totalPrises, "prise") .. ".")
	texteDiagnostic:SetText("Relevé de diagnostic : " .. (etat.debug and "actif" or "inactif") .. " (/zant debug)")
end

-- Peche.lua prévient quand l'arme retenue change : la page se réaffiche si on la regarde.
P.auChangement = function()
	local page, fenetre = ns.PageCourante(), ns.Fenetre()
	if texteEtat and page and page.id == "peche" and fenetre and fenetre:IsShown() then rafraichir() end
end

local function option(cadre, cle, y, libelle, aide)
	-- L'interrupteur commun (ns.Style.Interrupteur) : vert « Activé », rouge « Désactivé ».
	local bouton = S.Interrupteur(cadre, {
		largeur = 110, hauteur = 24, texteOui = "Activé", texteNon = "Désactivé",
		surClic = function()
			P.Regler(cle, not P.Reglages()[cle])
			rafraichir()
		end,
	})
	bouton:SetPoint("TOPLEFT", 4, y)

	local nom = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	nom:SetPoint("LEFT", bouton, "RIGHT", 12, 0)
	nom:SetText(libelle)

	local detail = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	detail:SetPoint("LEFT", nom, "RIGHT", 12, 0)
	detail:SetText(aide)

	boutons[cle] = bouton
end

local function creerMain(cadre, y)
	local icone = cadre:CreateTexture(nil, "ARTWORK")
	icone:SetSize(20, 20)
	icone:SetPoint("TOPLEFT", 4, y)
	icone:Hide()
	local texte = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texte:SetPoint("TOPLEFT", 30, y - 4)
	texte:SetJustifyH("LEFT")
	return { icone = icone, texte = texte }
end

-- Le bloc « Arme retenue » : les deux mains, puis « Retenir » et « Oublier ».
local function creerArme(cadre, y)
	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, y)
	titre:SetText("Arme retenue")

	mains.droite = creerMain(cadre, y - 30)
	mains.gauche = creerMain(cadre, y - 54)

	local retenir = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	retenir:SetSize(300, 24)
	retenir:SetPoint("TOPLEFT", 4, y - 82)
	retenir:SetText("Retenir ce que j'ai en main maintenant")

	local oublier = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	oublier:SetSize(100, 24)
	oublier:SetPoint("LEFT", retenir, "RIGHT", 8, 0)
	oublier:SetText("Oublier")

	texteArmeMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteArmeMessage:SetPoint("LEFT", oublier, "RIGHT", 12, 0)
	texteArmeMessage:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	texteArmeMessage:SetJustifyH("LEFT")

	retenir:SetScript("OnClick", function()
		local ok, texte = P.RetenirArmes()
		rafraichir()
		texteArmeMessage:SetText((ok and OUI or ATTENTION) .. "Pêche : " .. texte .. "|r")
	end)
	oublier:SetScript("OnClick", function()
		P.OublierArmes()
		rafraichir()
		texteArmeMessage:SetText("Arme oubliée : la prochaine prise en main sera retenue.")
	end)

	texteArmeAide = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteArmeAide:SetPoint("TOPLEFT", 4, y - 112)
	texteArmeAide:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	texteArmeAide:SetJustifyH("LEFT")

	ns.pagePeche.retenir, ns.pagePeche.oublier = retenir, oublier
	ns.pagePeche.armeMessage, ns.pagePeche.armeAide = texteArmeMessage, texteArmeAide
end

local function creer(cadre)
	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", 4, -4)
	titre:SetText("Pêche")

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteEtat:SetPoint("TOPLEFT", 4, -36)
	texteEtat:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	texteEtat:SetHeight(100)
	texteEtat:SetJustifyH("LEFT")
	texteEtat:SetJustifyV("TOP")

	creerArme(cadre, -146)

	local titreOptions = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titreOptions:SetPoint("TOPLEFT", 4, -290)
	titreOptions:SetText("Options")

	option(cadre, "son", -322, "Son de pêche", "Pendant la pêche : effets sonores au maximum, musique et ambiance coupées. Rendu ensuite.")
	option(cadre, "ramassage", -354, "Ramassage", "Le butin de pêche est pris tout seul.")
	option(cadre, "equiper", -386, "Canne et arme", "La touche de pêche équipe la canne si elle n'est pas en main ; la touche « reprendre mon arme » remet l'arme retenue.")

	texteDelai = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texteDelai:SetPoint("TOPLEFT", 4, -426)
	texteDelai:SetWidth(330)
	texteDelai:SetJustifyH("LEFT")

	local moins = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	moins:SetSize(28, 24)
	moins:SetPoint("LEFT", texteDelai, "RIGHT", 8, 0)
	moins:SetText("-")
	moins:SetScript("OnClick", function()
		P.ReglerDelai(R.Delai(P.Reglages().delai) - R.DELAI_PAS)
		rafraichir()
	end)

	local plus = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	plus:SetSize(28, 24)
	plus:SetPoint("LEFT", moins, "RIGHT", 4, 0)
	plus:SetText("+")
	plus:SetScript("OnClick", function()
		P.ReglerDelai(R.Delai(P.Reglages().delai) + R.DELAI_PAS)
		rafraichir()
	end)

	-- Quand le son redevient normal : phrase tenue à jour avec le délai réglé.
	texteSon = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteSon:SetPoint("TOPLEFT", 4, -456)
	texteSon:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	texteSon:SetJustifyH("LEFT")

	local titreStats = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	titreStats:SetPoint("TOPLEFT", 4, -502)
	titreStats:SetText("Statistiques")

	texteStats = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteStats:SetPoint("TOPLEFT", 4, -534)
	texteStats:SetJustifyH("LEFT")

	local actualiser = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	actualiser:SetSize(110, 24)
	actualiser:SetPoint("TOPLEFT", 4, -586)
	actualiser:SetText("Actualiser")
	actualiser:SetScript("OnClick", rafraichir)

	-- Discret : le relevé ne se remplit qu'en mode debug, autant le savoir avant de pêcher.
	texteDiagnostic = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	texteDiagnostic:SetPoint("LEFT", actualiser, "RIGHT", 16, 0)

	ns.pagePeche.moins, ns.pagePeche.plus, ns.pagePeche.etat, ns.pagePeche.stats, ns.pagePeche.son = moins, plus, texteEtat, texteStats, texteSon
	ns.pagePeche.diagnostic = texteDiagnostic
end

local function afficher()
	texteArmeMessage:SetText("") -- le résultat d'un vieux clic ne reste pas d'une visite à l'autre
	rafraichir()
end

ns.Page({ id = "peche", titre = "Pêche", ordre = 400, creer = creer, afficher = afficher })
