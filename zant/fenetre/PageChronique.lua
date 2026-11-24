-- zant, page « Chronique » : le journal d'aventure du personnage, écrit comme un carnet de voyage.
-- En tête, le résumé du personnage. Puis le récit, du plus récent au plus ancien : un titre par
-- jour (« Samedi 22 novembre 2026 »), une ligne par séance de jeu, une ligne par moment (heure,
-- icône de sa sorte, phrase, lieu). Chaque sorte de moment se cache d'un clic sur son bouton ;
-- un clic droit ne garde qu'elle ; « Tout » affiche tout ou cache tout. Les captures d'écran
-- voisines tiennent sur une ligne (J.Recit), le détail est dans l'infobulle.
-- Une zone « Chercher un mot » filtre le récit ; une zone « Noter quelque chose » ajoute une
-- ligne libre, datée. À droite : les régions les plus fréquentées et les captures d'écran.
--
-- La liste ne crée que les lignes visibles et les réutilise : la molette (ou le curseur) fait
-- glisser le récit dessous, même avec 2 000 moments. Toute la logique est dans
-- modules/ChroniqueJournal.lua (J.Recit, J.Resume) ; cette page ne fait que l'afficher.
-- Elle n'écrit rien en s'affichant. Trois gestes du joueur écrivent : cacher une sorte
-- (ZantCharDB.chronique.masques), noter une ligne et régler la capture automatique (par le module).
local _, ns = ...

local J = ns.ChroniqueJournal
local C = ns.EconomieCalculs
local S = ns.Style

local ZONES = 5
local LARGEUR_DROITE = 320
local HAUT_LISTE = 152        -- place prise par le titre, le résumé, les filtres et les saisies
local BAS_LISTE = 24          -- place du message, sous la liste
local HAUTEUR_LIGNE = 24
local LARGEUR_BARRE = 22      -- curseur de défilement, à droite de la liste
local PAS_MOLETTE = 3         -- lignes par cran de molette
local PAR_RANGEE = 7          -- boutons de filtre par rangée
local LARGEUR_FILTRE = 108    -- largeur d'un bouton de filtre
local ALPHA_CACHE = 0.55      -- un bouton de sorte cachée est estompé
-- Le curseur des barres de défilement du jeu (Blizzard_SharedXML/HybridScrollFrame.xml:43-46).
local CURSEUR = "Interface\\Buttons\\UI-ScrollBar-Knob"
local ICONES = "Interface\\Icons\\"

-- Icône de chaque sorte de moment ajoutée par la version 2 (les autres sont dans S.ICONES,
-- Fenetre.lua). Chaque fichier est cité dans le code Blizzard de ce client ; un atlas inconnu
-- ou une icône absente donne le point d'interrogation, jamais une erreur.
local ICONES_SORTES = {
	zone = { "ui-hud-minimap-tracking-button", ICONES .. "Ability_Tracking" },        -- comme S.ICONES.zone
	decouverte = { ICONES .. "Ability_Tracking" },                                    -- Blizzard_ActionBar/Shared/PetActionBar.lua:9
	hautfait = { ICONES .. "Achievement_General_StayClassy" },                        -- Blizzard_Communities/CommunitiesFrame.lua:1439
	metier = { ICONES .. "INV_MISC_WRENCH_01" },                                      -- Blizzard_Console/Blizzard_Console.xml:248
	quete = { "TurnInQuest", ICONES .. "Achievement_Quests_Completed_06" },           -- comme S.ICONES.quetes
	groupe = { ICONES .. "UI_Chat" },                                                 -- Blizzard_GamepadActionBars/TargetActionBars/ShortcutsActionBar.lua:84
	capture = { ICONES .. "INV_Misc_PocketWatch_01" },                                -- Blizzard_TimeManager/Mainline/Blizzard_TimeManager.xml:56
	note = { ICONES .. "INV_Misc_Note_06" },                                          -- Blizzard_EventTrace/Blizzard_EventTrace.toc:7
}

local AIDE_CAPTURES = "Chaque capture d'écran que tu prends est notée dans le journal, avec l'heure et le lieu. "
	.. "Les images sont dans le dossier « Screenshots » du jeu. Leur nom contient la date et l'heure : "
	.. "WoWScrnShot_MMJJAA_HHMMSS.jpg (mois, jour, année, puis heure, minute, seconde). "
	.. "Le nom écrit dans le journal est juste à quelques secondes près."
local INVITE_NOTE = "Écris ici une ligne pour ton journal, puis Entrée"
local INVITE_RECHERCHE = "Chercher un mot"

local cadrePage, zoneListe, barre
local rangees = {}        -- lignes visibles, créées à la demande et réutilisées
local boutonsFiltres = {} -- [id de sorte] = bouton, plus « tout » ; `allume` : la sorte est affichée
local plaquesFiltres = {} -- [id de sorte] = la plaque (sélecteur à une position) qui porte le bouton
local lignesZones, barresZones = {}, {}
local texteEtat, texteResume, texteMessage, texteCompte
local saisieRecherche, saisieNote, boutonNote, interrupteur
local recit = {}          -- les lignes du récit (J.Recit), toutes
local moments = 0         -- nombre de moments retenus par les filtres
local premier = 0         -- nombre de lignes du récit au-dessus de la première ligne visible
local visibles = 1        -- nombre de lignes que la liste peut montrer
local mot = ""            -- le texte de « Chercher un mot »
local masquesLocaux = {}  -- sortes cachées quand il n'y a pas de données où les ranger
local enReglage = false   -- le curseur est en train d'être réglé par nous

-- Accès pour les essais à blanc.
ns.pageChronique = {
	rangees = rangees, filtres = boutonsFiltres, zones = lignesZones, barres = barresZones,
	Etat = function() return premier, visibles, #recit, moments, mot end,
	Recit = function() return recit end,
}

local function lisible(valeur, sorte)
	if type(issecretvalue) == "function" and issecretvalue(valeur) then return nil end
	if type(valeur) ~= sorte then return nil end
	return valeur
end

local function montrer(objet, visible)
	if visible then objet:Show() else objet:Hide() end
end

local function donneesChronique()
	local donnees = ZantCharDB.chronique
	if type(donnees) ~= "table" then return nil end
	return donnees
end

-- Les sortes cachées : rangées avec le journal du personnage quand il existe.
local function masques()
	local donnees = donneesChronique()
	if donnees and type(donnees.masques) == "table" then return donnees.masques end
	return masquesLocaux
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

local function dire(message)
	if texteMessage then texteMessage:SetText(message or "") end
end

---------------------------------------------------------------------------
-- Lignes de la liste
---------------------------------------------------------------------------
-- Au survol d'un moment : la phrase entière, la date et le lieu (une ligne trop longue est
-- coupée à l'écran). GameTooltip : même usage que PageCarte.lua et PageReglages.lua.
local function survol(rangee)
	local ligne = rangee.ligne
	local bulle = ns.Resoudre("GameTooltip")
	if not ligne or ligne.sorte ~= "moment" or type(bulle) ~= "table" then return end
	bulle:SetOwner(rangee.cadre, "ANCHOR_RIGHT")
	bulle:SetText(J.Jour(ligne.entree.t) .. ", " .. ligne.heure, S.OR[1], S.OR[2], S.OR[3])
	bulle:AddLine(ligne.phrase, 1, 1, 1, true)
	if ligne.lieu ~= "" then bulle:AddLine(ligne.lieu, 0.7, 0.7, 0.7, true) end
	-- Captures regroupées : les noms des images, de la première à la dernière.
	local fichiers, reste = J.FichiersDeCaptures(ligne.captures)
	if #fichiers > 0 then
		bulle:AddLine(" ")
		bulle:AddLine("Première image : " .. fichiers[1], S.OR[1], S.OR[2], S.OR[3], true)
		for i = 2, #fichiers do bulle:AddLine(fichiers[i], 0.85, 0.85, 0.85) end
		if reste > 0 then bulle:AddLine("… et " .. reste .. (reste > 1 and " autres" or " autre"), 0.7, 0.7, 0.7) end
	end
	bulle:Show()
end

local function finSurvol()
	local bulle = ns.Resoudre("GameTooltip")
	if type(bulle) == "table" then bulle:Hide() end
end

local function creerRangee(i)
	local r = {}
	r.cadre = CreateFrame("Frame", nil, zoneListe)
	r.cadre:SetHeight(HAUTEUR_LIGNE)
	r.cadre:SetPoint("TOPLEFT", zoneListe, "TOPLEFT", 0, -(i - 1) * HAUTEUR_LIGNE)
	r.cadre:SetPoint("TOPRIGHT", zoneListe, "TOPRIGHT", 0, -(i - 1) * HAUTEUR_LIGNE)
	r.cadre:EnableMouse(true)
	r.cadre:SetScript("OnEnter", function() survol(r) end)
	r.cadre:SetScript("OnLeave", finSurvol)
	r.fond = r.cadre:CreateTexture(nil, "BACKGROUND")
	r.fond:SetAllPoints()
	r.fond:SetColorTexture(1, 1, 1, 0.04)
	r.trait = r.cadre:CreateTexture(nil, "ARTWORK")
	r.trait:SetHeight(1)
	r.trait:SetPoint("BOTTOMLEFT", r.cadre, "BOTTOMLEFT", 0, 1)
	r.trait:SetPoint("BOTTOMRIGHT", r.cadre, "BOTTOMRIGHT", 0, 1)
	r.trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)
	-- Titre de jour, en grand.
	r.jour = r.cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	r.jour:SetPoint("LEFT", r.cadre, "LEFT", 2, 1)
	r.jour:SetJustifyH("LEFT")
	r.jour:SetWordWrap(false)
	-- Moment : heure, icône, phrase, lieu.
	r.heure = r.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	r.heure:SetPoint("LEFT", r.cadre, "LEFT", 14, 0)
	r.heure:SetWidth(40)
	r.heure:SetJustifyH("LEFT")
	r.icone = r.cadre:CreateTexture(nil, "ARTWORK")
	r.icone:SetSize(18, 18)
	r.icone:SetPoint("LEFT", r.cadre, "LEFT", 58, 0)
	r.lieu = r.cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	r.lieu:SetPoint("RIGHT", r.cadre, "RIGHT", -6, 0)
	r.lieu:SetJustifyH("RIGHT")
	r.lieu:SetWordWrap(false)
	r.texte = r.cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	r.texte:SetPoint("LEFT", r.cadre, "LEFT", 84, 0)
	r.texte:SetPoint("RIGHT", r.lieu, "LEFT", -10, 0)
	r.texte:SetJustifyH("LEFT")
	r.texte:SetWordWrap(false)
	-- Séance de jeu ou résumé d'un jour : une ligne discrète, en retrait.
	r.note = r.cadre:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	r.note:SetPoint("LEFT", r.cadre, "LEFT", 14, 0)
	r.note:SetPoint("RIGHT", r.cadre, "RIGHT", -6, 0)
	r.note:SetJustifyH("LEFT")
	r.note:SetWordWrap(false)
	rangees[i] = r
	return r
end

local function iconeDe(texture, entree)
	if ICONES_SORTES[entree.type] then return S.Icone(texture, ICONES_SORTES[entree.type]) end
	return S.IconeEntree(texture, entree)
end

local function remplirRangee(r, ligne, rang)
	r.ligne = ligne
	if not ligne then
		r.cadre:Hide()
		return
	end
	local sorte = ligne.sorte
	local moment = sorte == "moment"
	montrer(r.jour, sorte == "jour")
	montrer(r.trait, sorte == "jour")
	montrer(r.heure, moment)
	montrer(r.icone, moment)
	montrer(r.texte, moment)
	montrer(r.lieu, moment)
	montrer(r.note, sorte == "seance" or sorte == "resume")
	montrer(r.fond, moment and rang % 2 == 0)
	r.jour:SetText(sorte == "jour" and ligne.texte or "")
	r.note:SetText((sorte == "seance" or sorte == "resume") and ligne.texte or "")
	r.heure:SetText(moment and ligne.heure or "")
	r.texte:SetText(moment and ligne.phrase or "")
	r.lieu:SetText(moment and ligne.lieu or "")
	if moment then r.iconePosee = iconeDe(r.icone, ligne.entree) else r.iconePosee = nil end
	r.cadre:Show()
end

-- Montre le récit à partir de la ligne `position` (0 = le plus récent), bornée.
local function defiler(position)
	local maximum = math.max(0, #recit - visibles)
	premier = math.min(math.max(math.floor((tonumber(position) or 0) + 0.5), 0), maximum)
	for i = 1, visibles do
		remplirRangee(rangees[i] or creerRangee(i), recit[premier + i], premier + i)
	end
	for i = visibles + 1, #rangees do remplirRangee(rangees[i], nil) end
	enReglage = true
	barre:SetMinMaxValues(0, maximum)
	barre:SetValue(premier)
	enReglage = false
	montrer(barre, maximum > 0)
end
ns.pageChronique.Defiler = defiler

---------------------------------------------------------------------------
-- Rafraîchissement
---------------------------------------------------------------------------
local function texteDuResume(donnees)
	local niveau = lisible(S.Appeler("UnitLevel", "player"), "number")
	local maintenant = ns.Actif("chronique") and lisible(S.Appeler("GetServerTime"), "number") or nil
	local r = J.Resume(donnees, niveau, maintenant)
	local function pluriel(n, un, plusieurs) return C.Nombre(n) .. " " .. (n > 1 and plusieurs or un) end
	return table.concat({
		type(r.niveau) == "number" and ("Niveau " .. r.niveau) or "Niveau inconnu",
		C.Duree(r.temps) .. " de jeu noté",
		pluriel(r.zones, "région visitée", "régions visitées"),
		pluriel(r.boss, "boss vaincu", "boss vaincus"),
		pluriel(r.morts, "mort", "morts"),
		pluriel(r.moments, "moment dans le journal", "moments dans le journal"),
	}, "  ·  ")
end

-- Vrai si aucune sorte n'est cachée.
local function toutAffiche(caches)
	for _, sorte in ipairs(J.SORTES) do
		if caches[sorte.id] then return false end
	end
	return true
end

-- Vrai si `id` est la seule sorte affichée.
local function seuleAffichee(caches, id)
	for _, sorte in ipairs(J.SORTES) do
		if (caches[sorte.id] == true) == (sorte.id == id) then return false end
	end
	return true
end

-- L'aspect d'un bouton de sorte, pour que l'état se voie d'un coup d'œil : affiché = plaque
-- éclairée d'or et texte blanc (la position choisie d'un sélecteur) ; caché = plaque sombre,
-- texte gris, le tout estompé.
local function reglerFiltre(id, allume)
	local plaque, bouton = plaquesFiltres[id], boutonsFiltres[id]
	plaque:Regler(allume and id or nil)
	bouton.allume = allume
	if not allume then bouton.texte:SetTextColor(S.GRIS[1], S.GRIS[2], S.GRIS[3]) end
	plaque:SetAlpha(allume and 1 or ALPHA_CACHE)
end

local function rafraichirFiltres()
	local caches = masques()
	for _, sorte in ipairs(J.SORTES) do reglerFiltre(sorte.id, not caches[sorte.id]) end
	reglerFiltre("tout", toutAffiche(caches))
end

local function rafraichir()
	if not cadrePage then return end
	local donnees = donneesChronique()
	local largeur, hauteur = taille(cadrePage)
	local hauteurListe = math.max(HAUTEUR_LIGNE * 4, hauteur - HAUT_LISTE - BAS_LISTE)
	visibles = math.max(1, math.floor(hauteurListe / HAUTEUR_LIGNE))
	zoneListe:SetSize(math.max(200, largeur - LARGEUR_DROITE - LARGEUR_BARRE - 20), visibles * HAUTEUR_LIGNE)

	recit, moments = J.Recit(donnees, { masques = masques(), mot = mot })
	if #recit == 0 then
		local message
		if mot ~= "" then
			message = "Aucun moment ne contient « " .. mot .. " ». Échap vide la recherche."
		elseif donnees and type(donnees.entrees) == "table" and #donnees.entrees > 0 then
			message = "Toutes les sortes de moments sont cachées : clique « Tout » pour les revoir."
		else
			message = "La chronique n'a encore rien enregistré pour ce personnage."
		end
		recit = { { sorte = "resume", texte = message } }
	end
	defiler(premier)
	rafraichirFiltres()

	texteResume:SetText(texteDuResume(donnees))
	texteCompte:SetText(moments .. " moment" .. (moments > 1 and "s" or "") .. " affiché" .. (moments > 1 and "s" or ""))
	if ns.Actif("chronique") then
		texteEtat:SetText("")
	else
		texteEtat:SetText("|cffffaa00Le module est désactivé (page « Réglages et santé ») : rien n'est enregistré en ce moment.|r")
	end
	montrer(saisieRecherche.invite, mot == "")
	montrer(saisieNote.invite, (lisible(saisieNote:GetText(), "string") or "") == "")

	local zones = J.ZonesLesPlusLongues(donnees and donnees.zones or {}, ZONES)
	for i = 1, ZONES do
		local zone = zones[i]
		lignesZones[i]:SetText(zone and ("%d. %s — %s"):format(i, zone.nom, C.Duree(zone.secondes)) or "")
		-- La barre compare chaque région à la plus fréquentée.
		if zone and zones[1].secondes > 0 then
			S.ReglerBarre(barresZones[i], zone.secondes / zones[1].secondes, "", S.OR)
			barresZones[i]:Show()
		else
			barresZones[i]:Hide()
		end
	end
	if #zones == 0 then lignesZones[1]:SetText("Aucune zone comptée pour l'instant.") end

	local capture = donnees ~= nil and donnees.capture == true
	if interrupteur.Regler then interrupteur:Regler(capture) else interrupteur:SetText(capture and "Oui" or "Non") end
	ns.pageChronique.capture = capture
end
ns.pageChronique.rafraichir = rafraichir

-- À chaque affichage de la page : retour au plus récent ; filtres et recherche gardés.
local function afficher()
	premier = 0
	dire("")
	rafraichir()
end

local function cacher()
	if saisieRecherche then saisieRecherche:ClearFocus() end
	if saisieNote then saisieNote:ClearFocus() end
	finSurvol()
end

---------------------------------------------------------------------------
-- Gestes du joueur
---------------------------------------------------------------------------
local function reglerToutes(caches, cachees)
	for _, sorte in ipairs(J.SORTES) do caches[sorte.id] = cachees or nil end
end

-- Clic : cache ou remontre une sorte de moments. « Tout » est une bascule : si tout est affiché,
-- il cache tout ; sinon il remontre tout.
local function basculerSorte(id)
	local caches = masques()
	if id == "tout" then
		reglerToutes(caches, toutAffiche(caches))
	else
		caches[id] = not caches[id] or nil
	end
	premier = 0
	rafraichir()
end

-- Clic droit : ne garder que cette sorte. Si elle est déjà seule (ou sur « Tout »), tout revient.
local function garderSeule(id)
	local caches = masques()
	if id == "tout" or seuleAffichee(caches, id) then
		reglerToutes(caches, false)
	else
		reglerToutes(caches, true)
		caches[id] = nil
	end
	S.Son("oui")
	premier = 0
	rafraichir()
end

-- L'infobulle d'un bouton de sorte : ce que font le clic et le clic droit.
local function survolFiltre(bouton, id, libelle)
	local bulle = ns.Resoudre("GameTooltip")
	if type(bulle) ~= "table" then return end
	bulle:SetOwner(bouton, "ANCHOR_TOP")
	if id == "tout" then
		bulle:SetText("Tout", S.OR[1], S.OR[2], S.OR[3])
		bulle:AddLine("Clic : tout afficher, ou tout cacher si tout est déjà affiché.", 1, 1, 1, true)
	else
		bulle:SetText(libelle, S.OR[1], S.OR[2], S.OR[3])
		bulle:AddLine("Clic : afficher ou cacher.", 1, 1, 1, true)
		bulle:AddLine("Clic droit : ne voir que cette sorte.", 1, 1, 1, true)
	end
	bulle:Show()
end

local function noter()
	local entree, raison = nil, "Le module Chronique est désactivé : la note n'a pas été enregistrée."
	if ns.Chronique then entree, raison = ns.Chronique.Noter(lisible(saisieNote:GetText(), "string") or "") end
	if entree then
		saisieNote:SetText("")
		saisieNote:ClearFocus()
		premier = 0
		rafraichir()
		local cachees = masques().notes and " (les notes sont cachées : clique « Notes » pour la voir)" or ""
		dire("C'est noté dans ton journal, à " .. J.Heure(entree.t) .. "." .. cachees)
	else
		dire(raison)
	end
end

local function basculerCapture()
	local donnees = donneesChronique()
	local etat, raison = nil, "Le module Chronique est désactivé : réglage inchangé."
	if ns.Chronique then etat, raison = ns.Chronique.ReglerCapture(not (donnees and donnees.capture == true)) end
	rafraichir()
	if etat == nil then
		dire(raison)
	elseif etat then
		dire("Capture automatique allumée : une image sera prise à chaque niveau gagné et à chaque boss vaincu.")
	else
		dire("Capture automatique éteinte.")
	end
end

---------------------------------------------------------------------------
-- Création
---------------------------------------------------------------------------
-- Une zone de saisie sur le modèle du jeu « InputBoxTemplate » (déjà employé par
-- PageOptionsAddons.lua, qui en cite les preuves : rien de sécurisé). Tant qu'elle a le clavier,
-- Échap lui revient : il la vide d'abord, puis lui fait lâcher le clavier.
local function creerSaisie(cadre, largeur, invite, lettres)
	local saisie = CreateFrame("EditBox", nil, cadre, "InputBoxTemplate")
	saisie:SetSize(largeur, 20)
	saisie:SetAutoFocus(false)
	saisie:SetMaxLetters(lettres)
	saisie.invite = saisie:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	saisie.invite:SetPoint("LEFT", saisie, "LEFT", 2, 0)
	saisie.invite:SetText(invite)
	saisie:SetScript("OnEscapePressed", function(self)
		if (lisible(self:GetText(), "string") or "") ~= "" then self:SetText("") else self:ClearFocus() end
	end)
	return saisie
end

local function creer(cadre)
	cadrePage = cadre
	S.Titre(cadre, "Chronique", 4, -4, S.ICONES.chronique)

	texteEtat = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	texteEtat:SetPoint("TOPLEFT", cadre, "TOPLEFT", 150, -8)
	texteEtat:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -8)
	texteEtat:SetJustifyH("LEFT")
	texteEtat:SetWordWrap(false)

	-- Le résumé du personnage.
	texteResume = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texteResume:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4, -38)
	texteResume:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, -38)
	texteResume:SetJustifyH("LEFT")
	texteResume:SetWordWrap(false)

	-- Les boutons de sortes, sur deux rangées : éclairé = affiché, grisé = caché. Chacun est un
	-- sélecteur commun à une seule position (S.Selecteur, Fenetre.lua) : la plaque de la fenêtre,
	-- son bruit de clic, et le clic gauche. Le clic droit passe par « OnMouseUp », que le jeu
	-- appelle avec le nom du bouton de la souris (même usage :
	-- Blizzard_Communities/ClubFinderApplicantList.lua:61-62) ; RegisterForClicks est protégé
	-- (SimpleButtonAPIDocumentation.lua:271-273), on ne s'en sert pas.
	local function boutonFiltre(id, libelle, rang)
		local plaque = S.Selecteur(cadre, { choix = { { valeur = id, texte = libelle } }, largeur = LARGEUR_FILTRE, hauteur = 22,
			surChoix = basculerSorte })
		plaque:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4 + ((rang - 1) % PAR_RANGEE) * (LARGEUR_FILTRE + 4), -60 - math.floor((rang - 1) / PAR_RANGEE) * 26)
		local bouton = plaque:Segment(id)
		bouton:SetScript("OnMouseUp", function(_, boutonSouris)
			if boutonSouris == "RightButton" then garderSeule(id) end
		end)
		bouton:SetScript("OnEnter", function(self) survolFiltre(self, id, libelle) end)
		bouton:SetScript("OnLeave", finSurvol)
		plaquesFiltres[id], boutonsFiltres[id] = plaque, bouton
	end
	boutonFiltre("tout", "Tout", 1)
	for i, sorte in ipairs(J.SORTES) do boutonFiltre(sorte.id, sorte.libelle, i + 1) end
	-- Le mode d'emploi, à droite des boutons.
	local aideFiltres = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aideFiltres:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4 + PAR_RANGEE * (LARGEUR_FILTRE + 4) + 8, -62)
	aideFiltres:SetPoint("RIGHT", cadre, "RIGHT", -8, 0)
	aideFiltres:SetJustifyH("LEFT")
	aideFiltres:SetJustifyV("TOP")
	aideFiltres:SetText("Clic : afficher ou cacher une sorte.\nClic droit : ne voir que celle-là.\n« Tout » : tout afficher ou tout cacher.")

	-- Chercher un mot, et noter quelque chose.
	saisieRecherche = creerSaisie(cadre, 170, INVITE_RECHERCHE, 40)
	saisieRecherche:SetPoint("TOPLEFT", cadre, "TOPLEFT", 10, -120)
	saisieRecherche:SetScript("OnTextChanged", function(self)
		local texte = lisible(self:GetText(), "string") or ""
		if texte == mot then return end
		mot, premier = texte, 0
		rafraichir()
	end)
	saisieRecherche:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)

	saisieNote = creerSaisie(cadre, 360, INVITE_NOTE, J.MAX_NOTE)
	saisieNote:SetPoint("LEFT", saisieRecherche, "RIGHT", 24, 0)
	saisieNote:SetScript("OnTextChanged", function(self)
		montrer(self.invite, (lisible(self:GetText(), "string") or "") == "")
	end)
	saisieNote:SetScript("OnEnterPressed", noter)
	boutonNote = CreateFrame("Button", nil, cadre, "UIPanelButtonTemplate")
	boutonNote:SetSize(160, 22)
	boutonNote:SetPoint("LEFT", saisieNote, "RIGHT", 8, 0)
	boutonNote:SetText("Noter quelque chose")
	boutonNote:SetScript("OnClick", noter)

	-- Le récit : les lignes visibles, la molette, un curseur à droite (Slider : même technique
	-- que PageOptionsAddons.lua, sans cadre défilant puisque les lignes sont réutilisées).
	zoneListe = CreateFrame("Frame", nil, cadre)
	zoneListe:SetPoint("TOPLEFT", cadre, "TOPLEFT", 0, -HAUT_LISTE)
	zoneListe:EnableMouseWheel(true)
	zoneListe:SetScript("OnMouseWheel", function(_, sens)
		sens = lisible(sens, "number")
		if sens then defiler(premier - sens * PAS_MOLETTE) end
	end)
	S.Panneau(zoneListe, 0.25)

	barre = CreateFrame("Slider", nil, cadre)
	barre:SetOrientation("VERTICAL")
	barre:SetWidth(16)
	barre:SetPoint("TOPLEFT", zoneListe, "TOPRIGHT", 4, 0)
	barre:SetPoint("BOTTOMLEFT", zoneListe, "BOTTOMRIGHT", 4, 0)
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

	texteCompte = cadre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	texteCompte:SetPoint("TOPRIGHT", zoneListe, "BOTTOMRIGHT", 0, -6)
	texteMessage = cadre:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	texteMessage:SetPoint("TOPLEFT", zoneListe, "BOTTOMLEFT", 4, -5)
	texteMessage:SetPoint("RIGHT", texteCompte, "LEFT", -10, 0)
	texteMessage:SetJustifyH("LEFT")
	texteMessage:SetWordWrap(false)
	texteMessage:SetTextColor(1, 0.82, 0)

	-- Colonne de droite : les régions avec une barre chacune, puis les captures d'écran.
	local droite = CreateFrame("Frame", nil, cadre)
	droite:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", 0, -HAUT_LISTE)
	droite:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", 0, 0)
	droite:SetWidth(LARGEUR_DROITE)
	S.Panneau(droite, 0.3)
	S.Titre(droite, "Régions les plus fréquentées", 12, -10)
	for i = 1, ZONES do
		local hauteur = -46 - (i - 1) * 40
		local ligne = droite:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		ligne:SetPoint("TOPLEFT", droite, "TOPLEFT", 14, hauteur)
		ligne:SetPoint("TOPRIGHT", droite, "TOPRIGHT", -12, hauteur)
		ligne:SetJustifyH("LEFT")
		ligne:SetWordWrap(false)
		lignesZones[i] = ligne
		local barreZone = S.Barre(droite, 8)
		barreZone:SetPoint("TOPLEFT", droite, "TOPLEFT", 14, hauteur - 18)
		barreZone:SetPoint("TOPRIGHT", droite, "TOPRIGHT", -12, hauteur - 18)
		barreZone:Hide()
		barresZones[i] = barreZone
	end

	local y = -46 - ZONES * 40 - 14
	S.Titre(droite, "Captures d'écran", 12, y)
	local aide = droite:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	aide:SetPoint("TOPLEFT", droite, "TOPLEFT", 14, y - 34)
	aide:SetWidth(LARGEUR_DROITE - 26)
	aide:SetJustifyH("LEFT")
	aide:SetJustifyV("TOP")
	aide:SetText(AIDE_CAPTURES)
	local libelle = droite:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	libelle:SetPoint("TOPLEFT", droite, "TOPLEFT", 14, y - 150)
	libelle:SetWidth(LARGEUR_DROITE - 26)
	libelle:SetJustifyH("LEFT")
	libelle:SetText("Capture automatique à chaque niveau gagné et à chaque boss vaincu :")
	-- L'interrupteur commun (Fenetre.lua, S.Interrupteur) ; sans lui, un bouton du jeu.
	if type(S.Interrupteur) == "function" then
		interrupteur = S.Interrupteur(droite, { largeur = 110, hauteur = 24, texteOui = "Oui", texteNon = "Non", non = "gris", surClic = basculerCapture })
	else
		interrupteur = CreateFrame("Button", nil, droite, "UIPanelButtonTemplate")
		interrupteur:SetSize(110, 24)
		interrupteur:SetScript("OnClick", basculerCapture)
	end
	interrupteur:SetPoint("TOPLEFT", droite, "TOPLEFT", 14, y - 188)

	local p = ns.pageChronique
	p.resume, p.message, p.compte, p.etat = texteResume, texteMessage, texteCompte, texteEtat
	p.recherche, p.saisieNote, p.boutonNote, p.interrupteur, p.barre = saisieRecherche, saisieNote, boutonNote, interrupteur, barre
end

ns.Page({ id = "chronique", titre = "Chronique", ordre = 200, creer = creer, afficher = afficher, cacher = cacher })
