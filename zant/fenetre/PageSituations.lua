-- zant, page « Mode cinéma ». Elle doit se lire en dix secondes, par quelqu'un qui ne connaît
-- aucun mot technique (retour du test 0.5.0 : jamais « posé », « voile », « situation ») :
--  * en tête, le gros interrupteur « Allumé / Éteint » (il fait comme la touche), la touche, et
--    deux phrases : allumé, l'interface s'efface et revient en combat ; éteint, rien ne se passe ;
--  * « Quand le mode cinéma est allumé » : quatre interrupteurs en clair et « Essayer 5 secondes » ;
--  * tout le reste dans cinq sections repliées (clic sur le titre) : ce qui reste visible (un
--    choix à trois positions par élément : Toujours / Au survol / Jamais ; pour l'infobulle
--    du jeu, qui n'apparaît que sous la souris, un simple Oui / Non), le chat, la caméra,
--    la minimap et les flèches, les réglages avancés (où sont descendus « Se lancer tout seul
--    avec la marche automatique » et la caméra d'épaule).
-- Rien n'est en dur pour la taille : la page mesure son cadre (repli sur ns.FENETRE) et, quand
-- les sections dépliées dépassent, elle défile à la molette.
--
-- Les interrupteurs et le choix à trois positions viennent de la fenêtre (ns.Style.Interrupteur,
-- ns.Style.Selecteur) quand ils existent ; sinon la page dessine les siens.
--
-- Preuves : ScrollFrame et SetScrollChild / SetVerticalScroll (SimpleScrollFrameAPIDocumentation.lua:91
-- et 103 ; un ScrollFrame sans modèle : ForeverGoalTracker/Core.lua:3440), EnableMouseWheel
-- (SimpleScriptRegionAPIDocumentation.lua:95), script OnMouseWheel (Blizzard_SharedXML/HybridScrollFrame.xml:181),
-- Button:SetEnabled (SimpleButtonAPIDocumentation.lua:336). Aucun bouton sécurisé ici.
local _, ns = ...

local R = ns.SituationsRegles
local S = ns.Situations
local St = ns.Style

local ID = "situations"
local PRINCIPALE = "voyage"     -- la marche automatique : ses réglages sont ceux du haut de la page
local PAS_MOLETTE = 60          -- pixels par cran de molette
local LARGEUR_ASCENSEUR = 12    -- place gardée à droite pour le repère de défilement
local HAUTEUR_TITRE = 28        -- titre d'une section repliable
local HAUTEUR_LIGNE = 28
local VERT, GRIS = { 0.10, 0.45, 0.14 }, { 0.24, 0.24, 0.24 }
local ORANGE = "|cffffaa00"
local JAUNE = "|cffffd100"

-- Pourquoi le mode cinéma est allumé, dit simplement.
local CAUSES = {
	main = "par toi",
	voyage = "par la marche automatique",
	absent = "parce que tu es noté absent",
	repos = "parce que tu es au repos",
}

-- Ce qui allume le mode sans la touche, quand c'est sur Oui dans les réglages avancés.
local SEULS = {
	{ id = "voyage", quand = "avec la marche automatique" },
	{ id = "absent", quand = "quand tu es noté absent" },
	{ id = "repos", quand = "quand tu es au repos" },
}

-- Accès pour les essais à blanc.
local p = { lignes = {}, familles = {}, essentiel = {}, sections = {}, fleches = {}, visibles = {} }
ns.pageSituations = p

local cadrePage, defilement, contenu, repere
local largeurContenu, hauteurVisible, hauteurContenu, hauteurTete = 0, 0, 0, 0
local decalage = 0
local sections = {}
local bandesAvant -- épaisseur des bandes avant de les couper depuis la page (le temps de la séance)

---------------------------------------------------------------------------
-- Petites pièces : textes, boutons, interrupteurs, choix à trois positions
---------------------------------------------------------------------------
local function texte(parent, police)
	local t = parent:CreateFontString(nil, "OVERLAY", police or "GameFontHighlightSmall")
	t:SetJustifyH("LEFT")
	return t
end

local function bouton(parent, largeur, hauteur, clic)
	local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
	b:SetSize(largeur, hauteur or 22)
	b:SetScript("OnClick", clic)
	return b
end

-- Un interrupteur à deux états. Celui de la fenêtre (ns.Style.Interrupteur) s'il existe ; sinon
-- le dessin de la page : fond vert avec la pastille à droite, fond gris avec la pastille à gauche.
local function interrupteur(parent, clic, largeur, hauteur, police, texteOui, texteNon)
	largeur, hauteur = largeur or 64, hauteur or 22
	texteOui, texteNon = texteOui or "Oui", texteNon or "Non"
	if type(St.Interrupteur) == "function" then
		local commun = St.Interrupteur(parent, {
			largeur = largeur, hauteur = hauteur, texteOui = texteOui, texteNon = texteNon,
			non = "gris", surClic = function() clic() end,
		})
		if type(commun) == "table" then
			commun.commun, commun.ditOui, commun.ditNon = true, texteOui, texteNon
			return commun
		end
	end
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(largeur, hauteur)
	b.commun, b.ditOui, b.ditNon = false, texteOui, texteNon
	b.fond = b:CreateTexture(nil, "BACKGROUND")
	b.fond:SetAllPoints(b)
	b.pastille = b:CreateTexture(nil, "ARTWORK") -- repli : dessin de la page
	b.pastille:SetSize(hauteur - 6, hauteur - 6)
	b.pastille:SetColorTexture(0.92, 0.92, 0.92, 1)
	local survol = b:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints(b)
	survol:SetColorTexture(1, 1, 1, 0.15)
	b.etat = b:CreateFontString(nil, "OVERLAY", police or "GameFontHighlight")
	b:SetScript("OnClick", function() clic() end)
	return b
end

-- `actif` à false : l'interrupteur est grisé et ne répond plus. Les champs oui, actif et dit
-- (le texte montré) sont tenus ici dans les deux cas : ils servent aux essais à blanc, et
-- n'entrent pas en conflit avec ceux de l'interrupteur commun (etat, texte, utilisable).
local function reglerInterrupteur(b, oui, actif)
	b.oui, b.actif = oui == true, actif ~= false
	b.dit = b.oui and b.ditOui or b.ditNon
	if b.commun then
		b:Regler(b.oui)
		b:Activer(b.actif)
		return
	end
	b:SetEnabled(b.actif)
	b:SetAlpha(b.actif and 1 or 0.4)
	b.etat:ClearAllPoints()
	b.pastille:ClearAllPoints()
	if b.oui then
		b.fond:SetColorTexture(VERT[1], VERT[2], VERT[3], 1)
		b.pastille:SetPoint("RIGHT", b, "RIGHT", -3, 0)
		b.etat:SetPoint("LEFT", b, "LEFT", 8, 0)
	else
		b.fond:SetColorTexture(GRIS[1], GRIS[2], GRIS[3], 1)
		b.pastille:SetPoint("LEFT", b, "LEFT", 3, 0)
		b.etat:SetPoint("RIGHT", b, "RIGHT", -8, 0)
	end
	b.etat:SetText(b.dit)
end

-- Un bouton de choix parmi plusieurs : vert quand c'est le choix en cours.
local function boutonChoix(parent, largeur, libelle, clic)
	local b = CreateFrame("Button", nil, parent)
	b:SetSize(largeur, 24)
	b.fond = b:CreateTexture(nil, "BACKGROUND")
	b.fond:SetAllPoints(b)
	local survol = b:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints(b)
	survol:SetColorTexture(1, 1, 1, 0.15)
	b.etat = b:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	b.etat:SetPoint("CENTER", b, "CENTER", 0, 0)
	b.etat:SetText(libelle)
	b:SetScript("OnClick", clic)
	return b
end

local function reglerChoix(b, choisi, possible)
	b.choisi, b.actif = choisi == true, possible ~= false
	local ton = b.choisi and VERT or GRIS
	b.fond:SetColorTexture(ton[1], ton[2], ton[3], 1)
	b:SetEnabled(b.actif)
	b:SetAlpha(b.actif and 1 or 0.4)
end

-- Le choix à trois positions « Toujours / Au survol / Jamais ». Celui de la fenêtre
-- (ns.Style.Selecteur) s'il existe ; sinon trois boutons côte à côte. `surChoix(valeur)`.
local function selecteur(parent, largeur, surChoix)
	if type(St.Selecteur) == "function" then
		local choix = {}
		for i, c in ipairs(R.CHOIX_VISIBLE) do choix[i] = { valeur = c.valeur, texte = c.texte } end
		local commun = St.Selecteur(parent, { choix = choix, largeur = largeur, hauteur = 24, surChoix = surChoix })
		if type(commun) == "table" then
			commun.commun = true
			return commun
		end
	end
	local s = CreateFrame("Frame", nil, parent)
	s:SetSize(largeur, 24)
	s.commun, s.boutons = false, {}
	local ecart = 4
	local largeurBouton = math.floor((largeur - ecart * (#R.CHOIX_VISIBLE - 1)) / #R.CHOIX_VISIBLE)
	for i, choix in ipairs(R.CHOIX_VISIBLE) do
		local valeur = choix.valeur
		local b = boutonChoix(s, largeurBouton, choix.texte, function() surChoix(valeur) end)
		b:SetPoint("LEFT", s, "LEFT", (i - 1) * (largeurBouton + ecart), 0)
		s.boutons[valeur] = b
	end
	return s
end

-- Les champs choisi (la valeur) et actif sont tenus ici dans les deux cas (essais à blanc).
local function reglerSelecteur(s, valeur, actif)
	s.choisi, s.actif = valeur, actif ~= false
	if s.commun then
		s:Regler(valeur)
		s:Activer(s.actif)
		return
	end
	for v, b in pairs(s.boutons) do reglerChoix(b, v == valeur, s.actif) end
end

-- Une ligne « interrupteur, libellé, précision en petit ». Renvoie { bouton, libelle, detail }.
local function ligneInterrupteur(parent, x, y, libelle, clic, largeurLibelle)
	local ligne = {}
	ligne.bouton = interrupteur(parent, clic)
	ligne.bouton:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
	ligne.libelle = texte(parent, "GameFontHighlight")
	ligne.libelle:SetPoint("LEFT", ligne.bouton, "RIGHT", 12, 0)
	if largeurLibelle then ligne.libelle:SetWidth(largeurLibelle) end
	ligne.libelle:SetWordWrap(false)
	ligne.libelle:SetText(libelle)
	ligne.detail = texte(parent, "GameFontDisableSmall")
	ligne.detail:SetPoint("LEFT", ligne.libelle, "RIGHT", 12, 0)
	ligne.detail:SetPoint("RIGHT", parent, "RIGHT", -8, 0)
	ligne.detail:SetWordWrap(false)
	return ligne
end

-- Une ligne « libellé  [-] [+] ». Renvoie le libellé et les deux boutons.
local function ligneReglable(parent, x, y, largeur, moinsClic, plusClic)
	local libelle = texte(parent, "GameFontHighlight")
	libelle:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 4)
	libelle:SetWidth(largeur)
	libelle:SetWordWrap(false)
	local moins = bouton(parent, 26, 22, moinsClic)
	moins:SetPoint("TOPLEFT", parent, "TOPLEFT", x + largeur + 6, y)
	moins:SetText("-")
	local plus = bouton(parent, 26, 22, plusClic)
	plus:SetPoint("LEFT", moins, "RIGHT", 4, 0)
	plus:SetText("+")
	return libelle, moins, plus
end

---------------------------------------------------------------------------
-- Ce que la page dit
---------------------------------------------------------------------------
local function phraseActuelle()
	if not ns.Actif(ID) then return "En ce moment : rien. Le mode cinéma est désactivé dans « Réglages et santé »." end
	local etat, contexte, r = S.Etat(), S.Contexte(), S.Reglages()
	if contexte.essai and etat.active then
		local cause = contexte.essai ~= PRINCIPALE and CAUSES[contexte.essai]
		return "En ce moment : |cff40ff40essai de 5 secondes|r" .. (cause and (" (comme " .. cause .. ").") or ".")
	end
	if etat.active then
		return "En ce moment : |cff40ff40allumé|r " .. (CAUSES[etat.active] or "") .. "."
			.. (S.AuRepos() and " La caméra est à ta vue de repos." or "")
	end
	if S.Pose() then
		local suspendu = R.Suspendu(contexte)
		if suspendu == "combat" then return "En ce moment : allumé. Tu es en combat : l'interface est revenue, elle s'effacera de nouveau après." end
		if suspendu == "mort" then return "En ce moment : allumé. Tu es mort : l'interface est revenue." end
		if suspendu == "pause" then return "En ce moment : allumé. Le combat est fini : l'interface s'effacera de nouveau dans quelques secondes." end
		return "En ce moment : allumé."
	end
	if etat.congediee then
		return "En ce moment : éteint. Tu as fait revenir l'interface."
	end
	-- Ce qui peut l'allumer sans la touche (réglages avancés) : dit ici, pour qu'un mode qui
	-- s'allume « tout seul » ne soit jamais une surprise.
	local seuls = {}
	for _, seul in ipairs(SEULS) do
		local choix = r.situations[seul.id]
		if type(choix) == "table" and choix.active == true then seuls[#seuls + 1] = seul.quand end
	end
	if #seuls > 0 then
		return "En ce moment : éteint. Il s'allumera avec ta touche, ou tout seul " .. table.concat(seuls, ", ") .. "."
	end
	return "En ce moment : éteint. Appuie sur ta touche pour l'allumer."
end

-- « Touche : F9 », ou « aucune touche ». GetBindingKey : Blizzard_ActionBar/Shared/ActionButton.lua:499.
local function phraseTouche(liaison)
	local touche = type(GetBindingKey) == "function" and GetBindingKey(liaison) or nil
	touche = St.Texte(touche)
	if touche then return "Touche : " .. JAUNE .. touche .. "|r" end
	return "Touche : aucune (à choisir dans Échap > Options > Raccourcis > zant)"
end

local function nombreFamilles(reglages)
	local nombre = 0
	for _, famille in ipairs(R.FAMILLES_CHAT) do
		if reglages.chat.familles[famille.id] == true then nombre = nombre + 1 end
	end
	return nombre
end

local function texteChoix(valeur)
	for _, choix in ipairs(R.CHOIX_VISIBLE) do
		if choix.valeur == valeur then return choix.texte end
	end
	return ""
end

-- Ce qu'on dit à droite d'un élément de « Ce qui reste visible ».
local PRECISIONS = {
	chat = "Il revient aussi quand on t'écrit et quand tu écris.",
	minimap = "Ta touche de minimap : Toujours, puis comme avant.",
	quetes = "Celui du jeu et celui de Questie.",
}

---------------------------------------------------------------------------
-- Défilement et sections repliables
---------------------------------------------------------------------------
local function defilementMaxi()
	return math.max(0, hauteurContenu - hauteurVisible)
end

-- Place le contenu au décalage voulu (borné) et le repère à droite.
local function defilerVers(voulu)
	local maxi = defilementMaxi()
	decalage = math.max(0, math.min(maxi, voulu))
	defilement:SetVerticalScroll(decalage)
	if maxi <= 0 then
		repere:Hide()
		return
	end
	local hauteurRepere = math.max(24, hauteurVisible * hauteurVisible / hauteurContenu)
	repere:SetHeight(hauteurRepere)
	repere:ClearAllPoints()
	repere:SetPoint("TOPRIGHT", cadrePage, "TOPRIGHT", -2, -(hauteurVisible - hauteurRepere) * decalage / maxi)
	repere:Show()
end

-- Empile les sections sous l'en-tête : un titre toujours visible, le contenu seulement si la
-- section est dépliée. Recalcule la hauteur totale et le défilement possible.
local function disposer()
	local y = hauteurTete
	for _, section in ipairs(sections) do
		section.bouton:ClearAllPoints()
		section.bouton:SetPoint("TOPLEFT", contenu, "TOPLEFT", 0, -y)
		section.libelle:SetText((section.ouverte and "-   " or "+   ") .. section.titre)
		y = y + HAUTEUR_TITRE + 2
		if section.ouverte then
			section.cadre:ClearAllPoints()
			section.cadre:SetPoint("TOPLEFT", contenu, "TOPLEFT", 0, -y)
			section.cadre:Show()
			y = y + section.hauteur
		else
			section.cadre:Hide()
		end
		y = y + 6
	end
	hauteurContenu = y + 8
	contenu:SetHeight(hauteurContenu)
	defilerVers(decalage)
end

local function ouvrir(id, ouverte)
	local section = p.sections[id]
	if not section then return end
	if ouverte == nil then ouverte = not section.ouverte end
	section.ouverte = ouverte and true or false
	disposer()
end

-- `construire(cadre)` pose le contenu et renvoie sa hauteur.
local function creerSection(id, titre, construire)
	local section = { id = id, titre = titre, ouverte = false }
	local b = CreateFrame("Button", nil, contenu)
	b:SetSize(largeurContenu, HAUTEUR_TITRE)
	local fond = b:CreateTexture(nil, "BACKGROUND")
	fond:SetAllPoints(b)
	fond:SetColorTexture(0, 0, 0, 0.5)
	local survol = b:CreateTexture(nil, "HIGHLIGHT")
	survol:SetAllPoints(b)
	survol:SetColorTexture(St.OR[1], St.OR[2], St.OR[3], 0.15)
	section.libelle = texte(b, "GameFontNormal")
	section.libelle:SetPoint("LEFT", b, "LEFT", 10, 0)
	section.resume = texte(b, "GameFontDisableSmall")
	section.resume:SetPoint("RIGHT", b, "RIGHT", -10, 0)
	b:SetScript("OnClick", function() ouvrir(id) end)
	section.bouton = b

	section.cadre = CreateFrame("Frame", nil, contenu)
	section.cadre:SetWidth(largeurContenu)
	St.Panneau(section.cadre, 0.25)
	section.hauteur = construire(section.cadre)
	section.cadre:SetHeight(section.hauteur)
	section.cadre:Hide()

	sections[#sections + 1] = section
	p.sections[id] = section
end

---------------------------------------------------------------------------
-- Rafraîchissement : tout est relu dans les réglages
---------------------------------------------------------------------------
local function rafraichir()
	local r = S.Reglages()
	local principale = r.situations[PRINCIPALE].effets
	local actif = ns.Actif(ID)

	p.etat:SetText(actif and "" or (ORANGE .. "Désactivé dans « Réglages et santé » : rien ne sera appliqué.|r"))
	reglerInterrupteur(p.cinema, S.Pose(), actif)
	p.toucheCinema:SetText(phraseTouche("ZANT_CINEMA"))
	p.actuelle:SetText(phraseActuelle())

	-- Quand le mode cinéma est allumé.
	local e = p.essentiel
	reglerInterrupteur(e.voile.bouton, principale.voile == true)
	e.voile.detail:SetText("Barres, portraits, sacs : tout disparaît en douceur.")
	reglerInterrupteur(e.bandes.bouton, r.bandes > 0)
	e.bandes.detail:SetText("Deux bandes en haut et en bas, comme au cinéma.")
	reglerInterrupteur(e.vue.bouton, principale.vue == true and r.vueMemorisee == true)
	if principale.vue == true and r.vueMemorisee ~= true then
		e.vue.detail:SetText(ORANGE .. "Aucune vue mémorisée : regarde « La caméra » plus bas.|r")
	else
		e.vue.detail:SetText("La caméra s'y replace une fois, puis tu la bouges comme tu veux.")
	end
	reglerInterrupteur(e.chat.bouton, r.chat.familles.chuchotement == true)
	e.chat.detail:SetText("La fenêtre de chat réapparaît seule quelques secondes.")

	-- Ce qui reste visible.
	local nombreToujours, nombreSurvol = 0, 0
	for _, element in ipairs(R.ELEMENTS) do
		local id = element.id
		local ligne = p.visibles[id]
		local existe = S.ElementDisponible(id)
		local choix = R.ChoixElement(r, id)
		reglerSelecteur(ligne.selecteur, choix, existe)
		ligne.valeur, ligne.actif = choix, existe
		ligne.detail:SetText(existe and (PRECISIONS[id] or "") or (ORANGE .. "introuvable ici|r"))
		if existe and choix == R.TOUJOURS then nombreToujours = nombreToujours + 1 end
		if existe and choix == R.SURVOL then nombreSurvol = nombreSurvol + 1 end
	end
	local infobullePossible = S.InfobulleDisponible()
	reglerInterrupteur(p.infobulle.bouton, R.Infobulle(r), infobullePossible)
	if not infobullePossible then
		p.infobulle.detail:SetText(ORANGE .. "introuvable ici|r")
	elseif R.Infobulle(r) then
		p.infobulle.detail:SetText("Sur un joueur, un monstre, et sur tout ce qui est resté affiché.")
	else
		p.infobulle.detail:SetText("Jamais dans le décor ; seulement sur ce qui est resté affiché.")
	end
	if nombreToujours + nombreSurvol == 0 then
		p.sections.visible.resume:SetText("tout est effacé")
	else
		p.sections.visible.resume:SetText(nombreToujours .. " toujours, " .. nombreSurvol .. " au survol")
	end

	-- Le chat.
	p.dureeChat:SetText("Le chat reste affiché " .. r.chat.duree .. " secondes")
	for _, famille in ipairs(R.FAMILLES_CHAT) do
		reglerInterrupteur(p.familles[famille.id], r.chat.familles[famille.id] == true)
	end
	local nombre = nombreFamilles(r)
	p.sections.chat.resume:SetText("reste " .. r.chat.duree .. " s, " .. nombre .. (nombre > 1 and " sortes de messages" or " sorte de messages"))

	-- La caméra.
	local vuePossible = S.VueDisponible()
	p.vue:SetEnabled(vuePossible)
	p.oublier:SetEnabled(vuePossible and r.vueMemorisee == true)
	p.essayerVue:SetEnabled(vuePossible and r.vueMemorisee == true)
	-- La vue de repos : mêmes boutons, mêmes phrases.
	local reposMemorisee = r.vueReposMemorisee == true
	p.vueRepos:SetEnabled(vuePossible)
	p.oublierRepos:SetEnabled(vuePossible and reposMemorisee)
	p.essayerRepos:SetEnabled(vuePossible and reposMemorisee)
	if not vuePossible then
		p.texteRepos:SetText(ORANGE .. "Ce client ne sait pas mémoriser une vue.|r")
	elseif reposMemorisee then
		p.texteRepos:SetText("|cff40ff40Vue de repos mémorisée.|r Mode cinéma allumé, la caméra la rejoint quand tu es au repos (tu choisis quand, juste en dessous) ; ensuite elle est à toi. (C'est la « vue 4 » du jeu.)")
	else
		p.texteRepos:SetText(ORANGE .. "Aucune vue de repos : rien ne se passe quand tu es au repos.|r Place la caméra, puis clique sur « Mémoriser ma vue de repos ». zant se sert de la « vue 4 » du jeu : si tu l'utilises déjà, elle sera remplacée.")
	end
	for _, declencheur in ipairs(R.DECLENCHEURS_REPOS) do
		local ligne = p.repos[declencheur.id]
		ligne.oui = R.ReposActif(r, declencheur.id)
		reglerInterrupteur(ligne.bouton, ligne.oui, vuePossible)
	end
	p.repos.absent.detail:SetText("Le jeu te note absent après quelques minutes sans rien toucher.")
	p.repos.immobile.libelle:SetText("quand je ne bouge plus depuis " .. r.reposDelai .. " secondes")
	p.repos.zone.detail:SetText("Tant que tu y restes, même en marchant.")
	if not vuePossible then
		p.texteRetour:SetText("")
	elseif not reposMemorisee then
		p.texteRetour:SetText(ORANGE .. "Ces trois choix ne font rien pour l'instant : aucune vue de repos n'est mémorisée.|r")
	elseif r.vueMemorisee == true then
		p.texteRetour:SetText("Seulement quand le mode cinéma est allumé ; éteint, la caméra ne bouge jamais. Quand tu reviens (tu bouges, tu n'es plus absent), la caméra rejoint ta première vue. Jamais en combat.")
	else
		p.texteRetour:SetText("Seulement quand le mode cinéma est allumé ; éteint, la caméra ne bouge jamais. " .. ORANGE .. "Quand tu reviens, la caméra reste où elle est : mémorise aussi ta première vue pour qu'elle y retourne.|r")
	end
	if not vuePossible then
		p.texteVue:SetText(ORANGE .. "Ce client ne sait pas mémoriser une vue.|r")
	elseif r.vueMemorisee == true then
		p.texteVue:SetText("|cff40ff40Vue mémorisée.|r La caméra s'y replace une seule fois, quand le mode cinéma s'allume ; ensuite elle est à toi. (C'est la « vue 5 » du jeu.)")
	else
		p.texteVue:SetText("Place la caméra comme tu l'aimes, puis clique sur « Mémoriser ». zant se sert de la « vue 5 » du jeu : si tu l'utilises déjà, elle sera remplacée.")
	end
	reglerInterrupteur(p.cameraLibre.bouton, r.cameraLibre == true)
	p.cameraLibre.detail:SetText("Le jeu ne la ramène plus de lui-même tant que le mode cinéma est allumé.")
	reglerInterrupteur(p.vueCourse.bouton, R.VueCourse(r), vuePossible)
	if not vuePossible then
		p.vueCourse.detail:SetText("Ce client ne sait pas mémoriser une vue.")
	elseif r.vueMemorisee ~= true then
		p.vueCourse.detail:SetText(ORANGE .. "Ne fait rien pour l'instant : aucune vue n'est mémorisée.|r")
	elseif principale.vue ~= true then
		p.vueCourse.detail:SetText(ORANGE .. "Ne fait rien pour l'instant : « ma vue » est sur Non, plus haut dans la page.|r")
	elseif R.VueCourse(r) then
		p.vueCourse.detail:SetText("Mode cinéma allumé seulement, une fois au départ de la course ; ensuite la caméra est à toi.")
	else
		p.vueCourse.detail:SetText("La course automatique ne touche pas à la caméra.")
	end
	p.sections.camera.resume:SetText((r.vueMemorisee == true and "vue mémorisée" or "aucune vue mémorisée")
		.. (reposMemorisee and ", vue de repos mémorisée" or ""))

	-- La minimap et les flèches.
	local minimapTrouvee = S.MinimapDisponible()
	local choixMinimap = R.ChoixElement(r, "minimap")
	if minimapTrouvee then
		p.toucheMinimap:SetText("La minimap se règle plus haut, dans « Ce qui reste visible » (en ce moment : " .. JAUNE .. texteChoix(choixMinimap)
			.. "|r). " .. phraseTouche("ZANT_CINEMA_MINIMAP") .. ". Elle la met sur « Toujours » ; un nouvel appui la remet comme avant.")
	else
		p.toucheMinimap:SetText(ORANGE .. "La minimap n'est pas à sa place habituelle : zant n'y touche pas.|r")
	end
	local cachable, objectif = S.FlechePersonnageReglable(), S.FlecheObjectifDisponible()
	local choix = R.Fleches(r.fleches)
	for _, fleche in ipairs(R.FLECHES) do
		local possible = (fleche.personnage or cachable) and (not fleche.objectif or objectif)
		reglerChoix(p.fleches[fleche.id], fleche.id == choix, possible)
	end
	local note = "La flèche de ton personnage est dessinée par le jeu sur la minimap : pour l'enlever, zant cache la carte entière tant que l'interface est effacée. La flèche d'objectif est la flèche dorée de GearQuest, avec la distance."
	if not cachable then
		note = note .. "\n" .. ORANGE .. "Ici, zant ne peut pas enlever la flèche de ton personnage sans risque : les choix sans elle sont grisés.|r"
	end
	if not objectif then
		note = note .. "\n" .. ORANGE .. "Pas de flèche d'objectif trouvée pour l'instant (GearQuest n'en affiche pas) : les choix avec elle sont grisés.|r"
	end
	p.texteFleches:SetText(note)
	p.sections.minimap.resume:SetText("minimap : " .. texteChoix(choixMinimap):lower())

	-- Réglages avancés.
	p.delai:SetText(r.delaiCombat > 0
		and ("Après un combat, attendre " .. r.delaiCombat .. " secondes avant d'effacer de nouveau l'interface")
		or "Après un combat, effacer de nouveau l'interface tout de suite")
	p.bandes:SetText(r.bandes > 0
		and ("Épaisseur des bandes noires : " .. r.bandes .. " % de l'écran chacune")
		or "Épaisseur des bandes noires : aucune bande")
	reglerInterrupteur(p.clic, r.clicRend == true)
	reglerInterrupteur(p.zoom, principale.zoom == true, S.ZoomDisponible())
	p.distance:SetText("Distance de la caméra rapprochée : " .. r.distanceZoom .. " mètres")
	p.texteZoom:SetText(S.ZoomDisponible() and "Ne sert pas quand une vue est mémorisée."
		or (ORANGE .. "Ce client ne sait pas rapprocher la caméra.|r"))
	reglerInterrupteur(p.epaule, principale.epaule == true)
	reglerInterrupteur(p.accord, r.accordCamera == true)
	if principale.epaule ~= true then
		p.texteAccord:SetText("Décale ton personnage sur le côté de l'écran. Fonction expérimentale du jeu, coupée au départ.")
	elseif r.accordCamera == true then
		p.texteAccord:SetText("Accord donné : zant coupe pendant ce temps l'option du jeu « garder le personnage centré », qui empêche la caméra de se décaler. Le jeu affiche chaque fois son avertissement « fonction expérimentale » : clique sur Accepter.")
	else
		p.texteAccord:SetText(ORANGE .. "Il manque ton accord : sans lui, rien ne se décale.|r Le jeu affiche chaque fois un avertissement « fonction expérimentale », qu'il te faudra accepter.")
	end
	reglerInterrupteur(p.auto.bouton, r.situations[PRINCIPALE].active == true)
	p.auto.detail:SetText(r.situations[PRINCIPALE].active == true
		and "Dès que ton personnage avance tout seul, sans toucher à ta touche."
		or "Sur Non : la marche automatique ne change rien, ni bandes, ni caméra.")
	for id, ligne in pairs(p.lignes) do
		local moment = r.situations[id]
		reglerInterrupteur(ligne.bouton, moment.active == true)
		for _, effet in ipairs(R.EFFETS) do
			reglerInterrupteur(ligne.effets[effet.id], moment.effets[effet.id] == true)
		end
	end
end

---------------------------------------------------------------------------
-- Construction
---------------------------------------------------------------------------
local function basculerEffet(effet, condition)
	local r = S.Reglages()
	local coche = r.situations[PRINCIPALE].effets[effet] == true
	S.ReglerEffet(PRINCIPALE, effet, not (coche and condition))
end

-- L'en-tête et « Quand le mode cinéma est allumé ». Renvoie la hauteur occupée.
local function creerTete()
	local titre = texte(contenu, "GameFontNormalLarge")
	titre:SetPoint("TOPLEFT", contenu, "TOPLEFT", 4, -4)
	titre:SetText("Mode cinéma")
	p.etat = texte(contenu)
	p.etat:SetPoint("LEFT", titre, "RIGHT", 16, 0)

	p.cinema = interrupteur(contenu, function() S.Basculer() end, 150, 36, "GameFontNormalLarge", "Allumé", "Éteint")
	p.cinema:SetPoint("TOPLEFT", contenu, "TOPLEFT", 4, -32)
	p.phrase = texte(contenu, "GameFontHighlight")
	p.phrase:SetPoint("TOPLEFT", p.cinema, "TOPRIGHT", 14, -1)
	p.phrase:SetPoint("RIGHT", contenu, "RIGHT", -8, 0)
	p.phrase:SetWordWrap(false)
	p.phrase:SetText("Allumé : l'interface s'efface. Elle revient dès que tu entres en combat, puis s'efface de nouveau.")
	p.toucheCinema = texte(contenu)
	p.toucheCinema:SetPoint("BOTTOMLEFT", p.cinema, "BOTTOMRIGHT", 14, 2)

	p.eteint = texte(contenu, "GameFontDisableSmall")
	p.eteint:SetPoint("TOPLEFT", contenu, "TOPLEFT", 4, -74)
	p.eteint:SetPoint("RIGHT", contenu, "RIGHT", -8, 0)
	p.eteint:SetWordWrap(false)
	p.eteint:SetText("Éteint : rien ne se passe, même pendant la marche automatique. C'est ta touche (ou ce bouton) qui décide.")

	p.actuelle = texte(contenu, "GameFontNormal")
	p.actuelle:SetPoint("TOPLEFT", contenu, "TOPLEFT", 4, -92)
	p.actuelle:SetPoint("RIGHT", contenu, "RIGHT", -8, 0)
	p.actuelle:SetWordWrap(false)

	St.Titre(contenu, "Quand le mode cinéma est allumé", 4, -118)
	local y = -150
	local function ligne(cle, libelle, clic)
		p.essentiel[cle] = ligneInterrupteur(contenu, 8, y, libelle, clic)
		y = y - HAUTEUR_LIGNE
	end
	ligne("voile", "Effacer l'interface", function() basculerEffet("voile", true) end)
	ligne("bandes", "Bandes noires", function()
		local r = S.Reglages()
		if r.bandes > 0 then
			bandesAvant = r.bandes
			S.ReglerBandes(0)
		else
			S.ReglerBandes(bandesAvant or R.BANDES_DEFAUT)
		end
	end)
	ligne("vue", "Replacer la caméra à ma vue mémorisée", function()
		basculerEffet("vue", S.Reglages().vueMemorisee == true)
		if S.Reglages().vueMemorisee ~= true then ouvrir("camera", true) end
	end)
	ligne("chat", "Montrer le chat quand on m'écrit", function()
		S.ReglerFamilleChat("chuchotement", S.Reglages().chat.familles.chuchotement ~= true)
	end)

	y = y - 6
	p.essayer = bouton(contenu, 180, 26, function() S.Essayer(PRINCIPALE) end)
	p.essayer:SetPoint("TOPLEFT", contenu, "TOPLEFT", 8, y)
	p.essayer:SetText("Essayer 5 secondes")
	local secours = texte(contenu, "GameFontDisableSmall")
	secours:SetPoint("LEFT", p.essayer, "RIGHT", 12, 0)
	secours:SetPoint("RIGHT", contenu, "RIGHT", -8, 0)
	secours:SetWordWrap(false)
	secours:SetText("Pour voir le résultat d'ici. Si un jour l'interface ne revient pas : tape /zant visible.")
	return -y + 26 + 14
end

-- Une ligne par élément : son nom, le choix à trois positions, une précision. Un élément
-- introuvable sur ce client est grisé.
local function creerVisible(cadre)
	local aide = texte(cadre)
	aide:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -8)
	aide:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	aide:SetJustifyV("TOP")
	aide:SetHeight(28)
	aide:SetText("Quand l'interface est effacée, tu choisis pour chaque élément. " .. JAUNE .. "Toujours|r : il reste affiché. "
		.. JAUNE .. "Au survol|r : il apparaît quand la souris passe dessus, puis s'efface. " .. JAUNE .. "Jamais|r : il reste effacé.")
	local LARGEUR_NOM, LARGEUR_CHOIX = 270, 300
	local y = -42
	for _, element in ipairs(R.ELEMENTS) do
		local id = element.id
		local ligne = {}
		ligne.libelle = texte(cadre, "GameFontHighlight")
		ligne.libelle:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y - 5)
		ligne.libelle:SetWidth(LARGEUR_NOM)
		ligne.libelle:SetWordWrap(false)
		ligne.libelle:SetText(element.libelle)
		-- Le même chemin pour le clic et pour les essais à blanc.
		ligne.choisir = function(valeur) S.ReglerVisible(id, valeur) end
		ligne.selecteur = selecteur(cadre, LARGEUR_CHOIX, ligne.choisir)
		ligne.selecteur:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10 + LARGEUR_NOM + 8, y)
		ligne.detail = texte(cadre, "GameFontDisableSmall")
		ligne.detail:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10 + LARGEUR_NOM + 8 + LARGEUR_CHOIX + 12, y - 6)
		ligne.detail:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
		ligne.detail:SetWordWrap(false)
		p.visibles[id] = ligne
		y = y - HAUTEUR_LIGNE
	end
	-- L'infobulle du jeu : elle n'apparaît que sous la souris, « Au survol » n'aurait pas de
	-- sens. Un simple Oui / Non, dans la colonne des choix.
	local infobulle = {}
	infobulle.libelle = texte(cadre, "GameFontHighlight")
	infobulle.libelle:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y - 5)
	infobulle.libelle:SetWidth(LARGEUR_NOM)
	infobulle.libelle:SetWordWrap(false)
	infobulle.libelle:SetText("L'infobulle au passage de la souris")
	infobulle.bouton = interrupteur(cadre, function() S.ReglerInfobulle(not R.Infobulle(S.Reglages())) end)
	infobulle.bouton:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10 + LARGEUR_NOM + 8, y - 1)
	infobulle.detail = texte(cadre, "GameFontDisableSmall")
	infobulle.detail:SetPoint("LEFT", infobulle.bouton, "RIGHT", 12, 0)
	infobulle.detail:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	infobulle.detail:SetWordWrap(false)
	p.infobulle = infobulle
	y = y - HAUTEUR_LIGNE
	local fleche = texte(cadre, "GameFontDisableSmall")
	fleche:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y - 4)
	fleche:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	fleche:SetWordWrap(false)
	fleche:SetText("La flèche dorée de GearQuest se règle plus bas, dans « La minimap et les flèches ». En combat, tout revient toujours.")
	return -y + 4 + 16 + 6
end

local function creerChat(cadre)
	p.dureeChat, p.chatMoins, p.chatPlus = ligneReglable(cadre, 10, -8, 250,
		function() S.ReglerDureeChat(S.Reglages().chat.duree - 2) end,
		function() S.ReglerDureeChat(S.Reglages().chat.duree + 2) end)
	local aide = texte(cadre, "GameFontDisableSmall")
	aide:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -40)
	aide:SetText("Même réglé sur « Jamais », le chat réapparaît quand tu écris, et pour ces messages :")

	local colonnes = 3
	local largeurColonne = math.floor((largeurContenu - 20) / colonnes)
	local rangs = math.ceil(#R.FAMILLES_CHAT / colonnes)
	for i, famille in ipairs(R.FAMILLES_CHAT) do
		local id = famille.id
		local colonne, rang = (i - 1) % colonnes, math.floor((i - 1) / colonnes)
		local case = interrupteur(cadre, function()
			S.ReglerFamilleChat(id, S.Reglages().chat.familles[id] ~= true)
		end)
		case:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10 + colonne * largeurColonne, -60 - rang * HAUTEUR_LIGNE)
		local nom = texte(cadre, "GameFontHighlight")
		nom:SetPoint("LEFT", case, "RIGHT", 10, 0)
		nom:SetWidth(largeurColonne - 64 - 20)
		nom:SetWordWrap(false)
		nom:SetText(famille.libelle)
		p.familles[id] = case
	end
	return 60 + rangs * HAUTEUR_LIGNE + 6
end

-- Deux vues, même présentation : « Mémoriser », « Essayer », « Oublier », puis une phrase.
-- Dessous : quand rejoindre la vue de repos (trois Oui / Non), puis les deux réglages communs.
local function creerCamera(cadre)
	local function texteSous(y)
		local t = texte(cadre)
		t:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
		t:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
		t:SetJustifyV("TOP")
		t:SetHeight(28)
		return t
	end

	p.vue = bouton(cadre, 220, 24, function() S.MemoriserVue() end)
	p.vue:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -8)
	p.vue:SetText("Mémoriser la vue actuelle")
	p.essayerVue = bouton(cadre, 90, 24, function() S.EssayerVue(false) end)
	p.essayerVue:SetPoint("LEFT", p.vue, "RIGHT", 6, 0)
	p.essayerVue:SetText("Essayer")
	p.oublier = bouton(cadre, 140, 24, function() S.OublierVue() end)
	p.oublier:SetPoint("LEFT", p.essayerVue, "RIGHT", 6, 0)
	p.oublier:SetText("Oublier la vue")
	p.texteVue = texteSous(-38)

	p.vueRepos = bouton(cadre, 220, 24, function() S.MemoriserVueRepos() end)
	p.vueRepos:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -74)
	p.vueRepos:SetText("Mémoriser ma vue de repos")
	p.essayerRepos = bouton(cadre, 90, 24, function() S.EssayerVue(true) end)
	p.essayerRepos:SetPoint("LEFT", p.vueRepos, "RIGHT", 6, 0)
	p.essayerRepos:SetText("Essayer")
	p.oublierRepos = bouton(cadre, 140, 24, function() S.OublierVueRepos() end)
	p.oublierRepos:SetPoint("LEFT", p.essayerRepos, "RIGHT", 6, 0)
	p.oublierRepos:SetText("Oublier la vue")
	p.texteRepos = texteSous(-104)

	local quand = texte(cadre, "GameFontNormal")
	quand:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -140)
	quand:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	quand:SetWordWrap(false)
	quand:SetText("La caméra rejoint ma vue de repos, quand le mode cinéma est allumé :")
	p.repos = {}
	local y = -162
	p.repos.absent = ligneInterrupteur(cadre, 10, y, "quand je suis noté absent (AFK)",
		function() S.ReglerRepos("absent", not R.ReposActif(S.Reglages(), "absent")) end)
	y = y - HAUTEUR_LIGNE
	-- « quand je ne bouge plus depuis N secondes » : l'interrupteur, puis le libellé réglable.
	p.repos.immobile = { bouton = interrupteur(cadre, function()
		S.ReglerRepos("immobile", not R.ReposActif(S.Reglages(), "immobile"))
	end) }
	p.repos.immobile.bouton:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
	p.repos.immobile.libelle, p.reposMoins, p.reposPlus = ligneReglable(cadre, 86, y, 330,
		function() S.ReglerReposDelai(S.Reglages().reposDelai - 5) end,
		function() S.ReglerReposDelai(S.Reglages().reposDelai + 5) end)
	y = y - HAUTEUR_LIGNE
	p.repos.zone = ligneInterrupteur(cadre, 10, y, "quand je suis dans une auberge ou une ville",
		function() S.ReglerRepos("zone", not R.ReposActif(S.Reglages(), "zone")) end)
	y = y - HAUTEUR_LIGNE
	p.texteRetour = texteSous(y - 2)
	y = y - 2 - 28 - 8

	p.cameraLibre = ligneInterrupteur(cadre, 10, y, "Laisser la caméra libre une fois en place",
		function() S.ReglerCameraLibre(S.Reglages().cameraLibre ~= true) end)
	y = y - HAUTEUR_LIGNE

	-- La précision est sur sa propre ligne, sous l'interrupteur : le libellé est long.
	p.vueCourse = ligneInterrupteur(cadre, 10, y, "Remettre ma vue quand je lance la course automatique",
		function() S.ReglerVueCourse(not R.VueCourse(S.Reglages())) end)
	p.vueCourse.detail:ClearAllPoints()
	p.vueCourse.detail:SetPoint("TOPLEFT", cadre, "TOPLEFT", 86, y - 26)
	p.vueCourse.detail:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	return -y + 48
end

local function creerMinimap(cadre)
	p.toucheMinimap = texte(cadre)
	p.toucheMinimap:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -8)
	p.toucheMinimap:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	p.toucheMinimap:SetJustifyV("TOP")
	p.toucheMinimap:SetHeight(28)

	local question = texte(cadre, "GameFontHighlight")
	question:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -44)
	question:SetText("Quand la minimap est effacée, laisser visible la flèche de :")
	local precedent
	for _, fleche in ipairs(R.FLECHES) do
		local id = fleche.id
		local b = boutonChoix(cadre, 150, fleche.libelle, function() S.ReglerFleches(id) end)
		if precedent then
			b:SetPoint("LEFT", precedent, "RIGHT", 6, 0)
		else
			b:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -66)
		end
		p.fleches[id] = b
		precedent = b
	end
	p.texteFleches = texte(cadre)
	p.texteFleches:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -98)
	p.texteFleches:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	p.texteFleches:SetJustifyV("TOP")
	p.texteFleches:SetHeight(54)
	return 158
end

local function creerAvance(cadre)
	local y = -8
	p.delai, p.delaiMoins, p.delaiPlus = ligneReglable(cadre, 10, y, 520,
		function() S.ReglerDelai(S.Reglages().delaiCombat - 5) end,
		function() S.ReglerDelai(S.Reglages().delaiCombat + 5) end)
	y = y - HAUTEUR_LIGNE
	p.bandes, p.bandesMoins, p.bandesPlus = ligneReglable(cadre, 10, y, 520,
		function() S.ReglerBandes(S.Reglages().bandes - 1) end,
		function() S.ReglerBandes(S.Reglages().bandes + 1) end)
	y = y - HAUTEUR_LIGNE - 2

	local clic = ligneInterrupteur(cadre, 10, y, "Un clic sur l'interface effacée la fait revenir",
		function() S.ReglerClic(S.Reglages().clicRend ~= true) end)
	clic.detail:SetText("Conseillé : un bouton invisible reçoit quand même tes clics.")
	p.clic = clic.bouton
	y = y - HAUTEUR_LIGNE

	local zoom = ligneInterrupteur(cadre, 10, y, "Rapprocher la caméra quand le mode cinéma est allumé",
		function() S.ReglerEffet(PRINCIPALE, "zoom", S.Reglages().situations[PRINCIPALE].effets.zoom ~= true) end)
	p.zoom, p.texteZoom = zoom.bouton, zoom.detail
	y = y - HAUTEUR_LIGNE
	p.distance, p.moins, p.plus = ligneReglable(cadre, 86, y, 344,
		function() S.ReglerDistance(S.Reglages().distanceZoom - 2) end,
		function() S.ReglerDistance(S.Reglages().distanceZoom + 2) end)
	y = y - HAUTEUR_LIGNE - 2

	-- La caméra d'épaule : descendue ici, décochée au départ (retour du test 0.4.1).
	p.epaule = interrupteur(cadre, function()
		S.ReglerEffet(PRINCIPALE, "epaule", S.Reglages().situations[PRINCIPALE].effets.epaule ~= true)
	end)
	p.epaule:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
	local nomEpaule = texte(cadre, "GameFontHighlight")
	nomEpaule:SetPoint("LEFT", p.epaule, "RIGHT", 12, 0)
	nomEpaule:SetText("Caméra par-dessus l'épaule")
	p.accord = interrupteur(cadre, function() S.DonnerAccord(S.Reglages().accordCamera ~= true) end)
	p.accord:SetPoint("LEFT", nomEpaule, "RIGHT", 28, 0)
	local nomAccord = texte(cadre, "GameFontHighlight")
	nomAccord:SetPoint("LEFT", p.accord, "RIGHT", 12, 0)
	nomAccord:SetText("Je donne mon accord")
	y = y - HAUTEUR_LIGNE
	p.texteAccord = texte(cadre)
	p.texteAccord:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
	p.texteAccord:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	p.texteAccord:SetJustifyV("TOP")
	p.texteAccord:SetHeight(28)
	y = y - 28 - 8

	-- Ce qui allume le mode cinéma sans la touche : tout est sur « Non » au départ (retour du
	-- test 0.5.0 : « c'est le raccourci qui décide »).
	local autres = texte(cadre, "GameFontNormal")
	autres:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
	autres:SetText("S'allumer tout seul, sans ta touche")
	y = y - 22
	p.auto = ligneInterrupteur(cadre, 10, y, "Se lancer tout seul avec la marche automatique", function()
		S.ReglerAuto(S.Reglages().situations[PRINCIPALE].active ~= true)
	end)
	y = y - HAUTEUR_LIGNE - 4

	local MOMENTS_EN_PLUS = {
		{ id = "absent", libelle = "Se lancer tout seul quand je suis noté absent (AFK)" },
		{ id = "repos", libelle = "Se lancer tout seul quand je suis au repos (ville, auberge)" },
	}
	local EFFETS_COURTS = { voile = "Effacer", vue = "Ma vue", epaule = "Épaule", zoom = "Rapprocher" }
	for _, moment in ipairs(MOMENTS_EN_PLUS) do
		local id = moment.id
		local ligne = { effets = {} }
		ligne.bouton = interrupteur(cadre, function()
			S.ReglerSituation(id, S.Reglages().situations[id].active ~= true)
		end)
		ligne.bouton:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y)
		local nom = texte(cadre, "GameFontHighlight")
		nom:SetPoint("LEFT", ligne.bouton, "RIGHT", 12, 0)
		nom:SetText(moment.libelle)
		y = y - HAUTEUR_LIGNE

		local x = 40
		for _, effet in ipairs(R.EFFETS) do
			local case = interrupteur(cadre, function()
				S.ReglerEffet(id, effet.id, S.Reglages().situations[id].effets[effet.id] ~= true)
			end)
			case:SetPoint("TOPLEFT", cadre, "TOPLEFT", x, y)
			local nomEffet = texte(cadre)
			nomEffet:SetPoint("LEFT", case, "RIGHT", 6, 0)
			nomEffet:SetWidth(74)
			nomEffet:SetWordWrap(false)
			nomEffet:SetText(EFFETS_COURTS[effet.id] or effet.libelle)
			ligne.effets[effet.id] = case
			x = x + 64 + 6 + 74 + 10
		end
		ligne.essayer = bouton(cadre, 150, 22, function() S.Essayer(id) end)
		ligne.essayer:SetPoint("TOPLEFT", cadre, "TOPLEFT", x + 6, y)
		ligne.essayer:SetText("Essayer 5 secondes")
		p.lignes[id] = ligne
		y = y - HAUTEUR_LIGNE - 4
	end

	local rappel = texte(cadre, "GameFontDisableSmall")
	rappel:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, y - 2)
	rappel:SetPoint("RIGHT", cadre, "RIGHT", -10, 0)
	rappel:SetJustifyV("TOP")
	rappel:SetHeight(26)
	rappel:SetText("L'interface revient toujours tout de suite en combat et à la mort. Une fenêtre que tu ouvres (carte, sacs, marchand, quête, butin) apparaît seule ; écrire dans le chat ne fait revenir que le chat.")
	return -y + 2 + 26 + 6
end

-- La taille réelle de la zone de contenu ; repli sur les dimensions de la fenêtre.
local function mesurer(cadre)
	local F = ns.FENETRE
	local largeur = St.Nombre(cadre:GetWidth())
	local hauteur = St.Nombre(cadre:GetHeight())
	if not largeur or largeur <= 0 then largeur = F.largeur - F.barre - F.marges.gauche - F.marges.droite end
	if not hauteur or hauteur <= 0 then hauteur = F.hauteur - F.marges.haut - F.marges.bas end
	return largeur, hauteur
end

local function creer(cadre)
	cadrePage = cadre
	local largeur
	largeur, hauteurVisible = mesurer(cadre)
	largeurContenu = largeur - LARGEUR_ASCENSEUR

	defilement = CreateFrame("ScrollFrame", nil, cadre)
	defilement:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, 0)
	defilement:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", -LARGEUR_ASCENSEUR, 0)
	contenu = CreateFrame("Frame", nil, defilement)
	contenu:SetSize(largeurContenu, hauteurVisible)
	defilement:SetScrollChild(contenu)
	defilement:EnableMouseWheel(true)
	defilement:SetScript("OnMouseWheel", function(_, cran)
		cran = St.Nombre(cran)
		if cran then defilerVers(decalage - cran * PAS_MOLETTE) end
	end)

	-- Le repère de défilement : un simple trait doré, visible seulement quand la page dépasse.
	repere = cadre:CreateTexture(nil, "OVERLAY")
	repere:SetWidth(4)
	repere:SetColorTexture(St.OR[1], St.OR[2], St.OR[3], 0.6)
	repere:Hide()

	hauteurTete = creerTete()
	creerSection("visible", "Ce qui reste visible", creerVisible)
	creerSection("chat", "Le chat", creerChat)
	creerSection("camera", "La caméra", creerCamera)
	creerSection("minimap", "La minimap et les flèches", creerMinimap)
	creerSection("avance", "Réglages avancés", creerAvance)
	disposer()

	-- Pour les essais à blanc.
	p.Ouvrir = ouvrir
	p.Molette = function(cran) defilement:GetScript("OnMouseWheel")(defilement, cran) end
	p.Mesures = function() return largeurContenu, hauteurVisible, hauteurContenu, decalage end
	p.repere = repere
end

-- La page se met à jour seule quand quelque chose change.
-- Seulement si elle se voit : IsShown reste vrai pour la page courante quand la fenêtre est
-- fermée, et la fenêtre relit tout à sa réouverture (« afficher »).
S.Observer(function()
	local fenetre = ns.Fenetre()
	if cadrePage and cadrePage:IsShown() and fenetre and fenetre:IsShown() then rafraichir() end
end)

ns.Page({ id = ID, titre = "Mode cinéma", ordre = 500, creer = creer, afficher = rafraichir })
