-- zant, pages « Options des addons » et « Raccourcis » : les règles, sans aucun appel au jeu.
-- Tri et rangement des panneaux d'options, regroupement des raccourcis, texte des touches,
-- détection des touches déjà prises. Tout ce fichier se teste en Lua simple
-- (outils/essais/essai-options.lua).
local _, ns = ...

local R = {}
ns.OptionsRegles = R

---------------------------------------------------------------------------
-- Options des addons
---------------------------------------------------------------------------

-- Les addons dont les vraies options ne sont pas (ou pas seulement) dans le panneau du jeu.
-- `objet` + `methode` : une méthode publique ; `commande` + `suite` : une commande slash.
-- `horsPanneau` : l'addon n'inscrit rien dans le panneau du jeu, il a sa propre fenêtre.
-- Un clic doit toujours OUVRIR, jamais refermer :
--   `argument` (et `memoire`, le chemin dans l'objet où l'addon garde sa dernière page) : donné à
--     la méthode quand, sans argument, elle bascule ;
--   `bascule` : le nom global de la fenêtre que la commande ouvre ET referme ; si elle est déjà
--     affichée, on n'appelle rien.
-- Preuves, lues dans les addons installés le 22/11/2026 :
--   ForeverCompanion/Options.lua:1012-1021 (FC:OpenOptions(pageId) ; sans argument, elle referme
--     la fenêtre déjà ouverte : ligne 1014 ; FC = ForeverCompanion, Core.lua:5-6). Son panneau du
--     jeu ne contient qu'un bouton (Options.lua:1023-1047), qui appelle
--     FC:OpenOptions(FC.db.char.options_page or "general") : ligne 1039.
--   OpenMap/Init.lua:36-41, 44-75 et 106-107 (/openmap sans mot connu ouvre ses réglages, et
--     mod:OpenMenu ouvre toujours : Map/Panel.lua:1727-1736) ; son panneau du jeu ne contient
--     qu'un bouton (Init.lua:91-104).
--   Books_on_map_Forever/Core/Commands.lua:42-43 et 83-84 (/bom seul : ns.ToggleOptions, qui
--     bascule : modules/Options.lua:526-529 ; sa fenêtre s'appelle BooksOnMapForeverOptions : :299).
--   WhatsTraining/FloatingFrame.lua:110-116 (/wt options : wt.OpenSettings, qui ouvre toujours :
--     Forever/Settings.lua:315-324).
R.OUVERTURES = {
	ForeverCompanion = { objet = "ForeverCompanion", methode = "OpenOptions", argument = "general", memoire = "db.char.options_page" },
	OpenMap = { commande = "OPENMAP", suite = "" },
	Books_on_map_Forever = { commande = "BOOKSONMAP", suite = "", bascule = "BooksOnMapForeverOptions", horsPanneau = true, titre = "Books on Map" },
	WhatsTraining = { commande = "WHATSTRAINING", suite = "options", horsPanneau = true, titre = "What's Training" },
}

-- Un nom réduit à ses lettres et chiffres, en minuscules, sans les codes de couleur du jeu
-- (« |cffrrggbb », « |r ») ni les textures (« |T…|t »). Sert à comparer deux noms.
function R.Normaliser(texte)
	if type(texte) ~= "string" then return "" end
	texte = texte:gsub("|T.-|t", ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
	return (texte:lower():gsub("[^%w]", ""))
end

-- Le dossier de l'addon qui porte ce nom de panneau, ou nil.
-- `addons` : liste de { dossier = , titre = }. On compare le nom du panneau au dossier et au
-- titre : égalité d'abord, sinon l'un contenu dans l'autre (4 caractères au moins), et alors
-- le plus proche en longueur gagne. Sert seulement à trouver l'icône et l'ouverture connue.
function R.TrouverDossier(nom, addons)
	local cherche = R.Normaliser(nom)
	if cherche == "" then return nil end
	local meilleur, ecart
	for _, addon in ipairs(addons or {}) do
		for _, candidat in ipairs({ R.Normaliser(addon.dossier), R.Normaliser(addon.titre) }) do
			if candidat == cherche then return addon.dossier end
			if #candidat >= 4 and #cherche >= 4
				and (candidat:find(cherche, 1, true) or cherche:find(candidat, 1, true)) then
				local difference = math.abs(#candidat - #cherche)
				if not ecart or difference < ecart then meilleur, ecart = addon.dossier, difference end
			end
		end
	end
	return meilleur
end

local function parNom(a, b)
	local na, nb = R.Normaliser(a.nom), R.Normaliser(b.nom)
	if na ~= nb then return na < nb end
	return (a.id or 0) < (b.id or 0)
end

-- La liste à afficher. `categories` : liste de { id, nom, sorte = "canvas" | "verticale" |
-- "inconnue", dossier, sous = { mêmes champs } }. `depliees` : [id] = true pour les lignes dont
-- on montre les sous-catégories. `fenetres` : addons hors panneau, { dossier = , nom = }.
-- `recherche` (facultatif) : ne garde que les addons dont le nom, ou celui d'une sous-catégorie,
-- contient ce texte (comparé sans majuscules, espaces ni ponctuation) ; une sous-catégorie
-- trouvée est montrée même si sa ligne est repliée.
-- Rend une liste d'éléments : { sorte = "ligne", categorie = , niveau = 0 ou 1, enfants = n },
-- { sorte = "titre", texte = }, { sorte = "fenetre", dossier = , nom = }.
-- Rien n'est modifié dans `categories` (on trie des copies).
function R.Elements(categories, depliees, fenetres, recherche)
	local elements = {}
	local cherche = R.Normaliser(recherche)
	local function correspond(nom)
		return cherche == "" or R.Normaliser(nom):find(cherche, 1, true) ~= nil
	end
	local triees = {}
	for _, categorie in ipairs(categories or {}) do triees[#triees + 1] = categorie end
	table.sort(triees, parNom)
	for _, categorie in ipairs(triees) do
		local sous = categorie.sous or {}
		local trouvees = {}
		for _, enfant in ipairs(sous) do
			if correspond(enfant.nom) then trouvees[#trouvees + 1] = enfant end
		end
		local elleMeme = correspond(categorie.nom)
		if elleMeme or #trouvees > 0 then
			elements[#elements + 1] = { sorte = "ligne", categorie = categorie, niveau = 0, enfants = #sous }
			-- Les sous-catégories gardent l'ordre choisi par l'addon (ses onglets).
			local montrees = {}
			if depliees and depliees[categorie.id] then
				montrees = sous
			elseif cherche ~= "" and not elleMeme then
				montrees = trouvees
			end
			for _, enfant in ipairs(montrees) do
				elements[#elements + 1] = { sorte = "ligne", categorie = enfant, niveau = 1, enfants = 0, parent = categorie }
			end
		end
	end
	local autres = {}
	for _, fenetre in ipairs(fenetres or {}) do
		if correspond(fenetre.nom) then autres[#autres + 1] = fenetre end
	end
	table.sort(autres, parNom)
	if #autres > 0 then
		elements[#elements + 1] = { sorte = "titre", texte = "Addons qui ont leur propre fenêtre d'options" }
		for _, fenetre in ipairs(autres) do
			elements[#elements + 1] = { sorte = "fenetre", dossier = fenetre.dossier, nom = fenetre.nom }
		end
	end
	return elements
end

-- La clé d'un élément, pour retrouver la ligne choisie d'un affichage à l'autre et d'une séance
-- à l'autre (les identifiants du jeu changent ; les noms, non). nil pour un titre.
function R.Cle(element)
	if type(element) ~= "table" then return nil end
	if element.sorte == "fenetre" then return "f:" .. tostring(element.dossier) end
	if element.sorte ~= "ligne" or type(element.categorie) ~= "table" then return nil end
	local nom = tostring(element.categorie.nom)
	if element.niveau == 1 and type(element.parent) == "table" then return "c:" .. tostring(element.parent.nom) .. "\n" .. nom end
	return "c:" .. nom
end

-- Si `cle` désigne une sous-catégorie : l'identifiant de la catégorie à déplier pour la voir.
function R.ParentDe(categories, cle)
	local nom = type(cle) == "string" and cle:match("^c:(.-)\n") or nil
	if not nom then return nil end
	for _, categorie in ipairs(categories or {}) do
		if categorie.nom == nom then return categorie.id end
	end
	return nil
end

-- L'élément à montrer en arrivant sur la page : celui de cette clé s'il est dans la liste,
-- sinon la première ligne. nil si la liste est vide.
function R.Choisir(elements, cle)
	local premier
	for _, element in ipairs(elements or {}) do
		if element.sorte ~= "titre" then
			premier = premier or element
			if cle ~= nil and R.Cle(element) == cle then return element end
		end
	end
	return premier
end

-- Où sont les options d'une ligne. `ici` : l'affichage dans zant est allumé ; `propre` : on
-- sait ouvrir la propre fenêtre d'options de cet addon.
--   "fenetre" : l'addon a sa propre fenêtre ; seul un bouton « Ouvrir » l'ouvre, jamais le clic sur la ligne ;
--   "ici"     : son panneau s'affiche dans zant ;
--   "jeu"     : son panneau ne s'ouvre que dans la fenêtre d'options du jeu.
function R.Mode(element, ici, propre)
	if element.sorte == "fenetre" or propre then return "fenetre" end
	if ici and type(element.categorie) == "table" and element.categorie.sorte == "canvas" then return "ici" end
	return "jeu"
end

-- Le jeu ferme zant quand il ouvre ses options : son panneau est un panneau « central »
-- (Blizzard_Settings_Shared/Blizzard_Registration.lua:3-10), et en montrer un ferme toutes les
-- fenêtres qui se ferment par Échap (Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua:
-- 288-289, puis 1168 et 1106-1116). C'est le comportement normal du jeu : on prévient, sans le
-- contourner.
R.FERME_ZANT = "En ouvrant ses options, le jeu ferme zant : c'est normal, rouvre-le ensuite."

-- Ce qu'on dit d'une ligne, sous son nom. nil s'il n'y a rien à préciser.
function R.Precision(mode, sorte)
	if mode == "fenetre" then return "Options dans sa propre fenêtre : bouton « Ouvrir »." end
	if mode == "ici" or sorte == "canvas" then return nil end
	if sorte == "verticale" then return "Dessiné par le jeu : s'ouvre dans les options du jeu." end
	return "Forme inconnue : s'ouvre dans les options du jeu."
end

-- Ce qu'on explique à droite quand les options de la ligne choisie ne sont pas affichées ici.
-- `raison` : pourquoi un panneau qui pourrait s'afficher ici ne l'est pas (combat, refus…).
function R.Explication(mode, nom, sorte, raison)
	nom = tostring(nom)
	if mode == "fenetre" then
		return "Cet addon a sa propre fenêtre d'options.\n\nClique « Ouvrir ses options » pour afficher celle de " .. nom .. "."
	end
	if mode == "ici" then
		return (raison or "Ces options ne sont pas affichées pour le moment.")
			.. "\n\nClique de nouveau sur la ligne pour les afficher ici, ou ouvre-les dans le jeu.\n\n" .. R.FERME_ZANT
	end
	if sorte == "verticale" then
		return "Ces options sont dessinées par le jeu : elles s'ouvrent dans la fenêtre d'options du jeu.\n\n" .. R.FERME_ZANT
	end
	if sorte == "canvas" then
		return "L'affichage ici est éteint (interrupteur du haut) : les options de " .. nom
			.. " s'ouvrent dans la fenêtre d'options du jeu.\n\n" .. R.FERME_ZANT
	end
	return "Ce panneau a une forme que zant ne connaît pas : il s'ouvre dans la fenêtre d'options du jeu.\n\n" .. R.FERME_ZANT
end

-- Le texte du gros bouton de droite, et celui du petit bouton de la ligne.
function R.TexteBouton(mode)
	return mode == "fenetre" and "Ouvrir ses options" or "Ouvrir dans le jeu"
end

function R.TexteBoutonLigne(mode)
	return mode == "fenetre" and "Ouvrir" or "Dans le jeu"
end

-- Ce qu'on dit quand un panneau affiché ici a été rendu sans clic ([raison donnée par le module]).
R.RAISONS_RENDU = {
	["options du jeu ouvertes"] = "Les options du jeu se sont ouvertes : le panneau a été rendu.",
	["début d'un combat"] = "Combat : le panneau a été rendu. Il reviendra tout seul après le combat.",
	["repris par un autre"] = "Le panneau a été repris par le jeu ou par son addon.",
}

---------------------------------------------------------------------------
-- Disposition dans une zone qui défile (les deux pages)
---------------------------------------------------------------------------

-- Pose les éléments bout à bout. `hauteurs` : [sorte] = hauteur. Rend les positions (distance
-- au haut de la liste) et la hauteur totale.
function R.Disposer(elements, hauteurs)
	local positions, total = {}, 0
	for i, element in ipairs(elements) do
		positions[i] = total
		total = total + (hauteurs[element.sorte] or 0)
	end
	return positions, total
end

-- Borne une position de défilement. Rend la position permise et le maximum.
function R.Borner(position, contenu, vue)
	local maximum = math.max(0, (contenu or 0) - (vue or 0))
	if type(position) ~= "number" or position ~= position then position = 0 end
	return math.min(math.max(position, 0), maximum), maximum
end

---------------------------------------------------------------------------
-- Raccourcis
---------------------------------------------------------------------------

-- Les catégories de raccourcis du jeu lui-même : toutes les valeurs de l'attribut `category`
-- des fichiers Bindings*.xml de Blizzard (Blizzard_FrameXML/Bindings_Camelot.xml et voisins,
-- Blizzard_Gamepad*, Blizzard_PingUI, Blizzard_Commentator, Blizzard_PTRFeedback), plus les
-- deux que le panneau du jeu ajoute (Blizzard_SettingsDefinitions_Frame/Mainline/KeybindingsOverrides.lua:24, 35).
-- Tout le reste vient d'un addon.
R.CATEGORIES_DU_JEU = {
	BINDING_HEADER_ACTIONBAR = true, BINDING_HEADER_ACTIONBAR2 = true, BINDING_HEADER_ACTIONBAR3 = true,
	BINDING_HEADER_ACTIONBAR4 = true, BINDING_HEADER_ACTIONBAR5 = true, BINDING_HEADER_ACTIONBAR6 = true,
	BINDING_HEADER_ACTIONBAR7 = true, BINDING_HEADER_ACTIONBAR8 = true, BINDING_HEADER_MULTIACTIONBAR = true,
	BINDING_HEADER_CAMERA = true, BINDING_HEADER_CHAT = true, BINDING_HEADER_COMMENTATOR = true,
	BINDING_HEADER_DEBUG = true, BINDING_HEADER_HOUSING_SYSTEM = true, BINDING_HEADER_INTERFACE = true,
	BINDING_HEADER_MISC = true, BINDING_HEADER_MOVEMENT = true, BINDING_HEADER_PING_SYSTEM = true,
	BINDING_HEADER_RAID_TARGET = true, BINDING_HEADER_TARGETING = true, BINDING_HEADER_VEHICLE = true,
	BINDING_HEADER_OTHER = true, WOWLABS_BINDING_HEADER = true, GAMEPAD_LABEL = true, PTR = true,
	["Gamepad Action Buttons"] = true,
}

-- Un raccourci sans catégorie est rangé par le jeu sous « Autres » (Keybindings.lua:245-246) :
-- ce sont ses raccourcis cachés (Bindings_Camelot.xml:1517, 1524). On ne les montre pas.
function R.EstDuJeu(categorie)
	return categorie == nil or R.CATEGORIES_DU_JEU[categorie] == true
end

-- Une ligne de la liste du jeu qui n'est pas un raccourci : un intertitre (« HEADER_… ») ou un
-- texte d'introduction (« PREFACE… »). Même test que Keybindings.lua:194 et 251-254.
function R.EstIntertitre(action)
	return type(action) == "string" and action:sub(1, 6) == "HEADER"
end

function R.EstPreface(action)
	return type(action) == "string" and action:sub(1, 7) == "PREFACE"
end

-- Le nom lisible d'un raccourci : le texte que l'addon a donné (« BINDING_NAME_<action> »,
-- comme Blizzard_SharedXML/BindingUtil.lua:142-149), sinon une phrase pour un raccourci qui
-- clique un bouton (« CLICK Cadre:Bouton »), sinon le nom technique.
-- `textes(cle)` : rend le texte du jeu de ce nom, ou nil.
function R.NomAction(action, textes)
	local nom = textes("BINDING_NAME_" .. action)
	if type(nom) == "string" and nom ~= "" then return nom end
	local cadre = action:match("^CLICK%s+([^:]+)")
	if cadre then return "Clic sur le bouton " .. cadre end
	return action
end

-- Le titre d'une catégorie, comme le jeu le calcule (Keybindings.lua:220-227) : le texte du jeu
-- qui porte ce nom s'il existe, sinon le nom lui-même. C'est aussi le nom de la section dans le
-- panneau du jeu.
function R.TitreCategorie(categorie, textes)
	local texte = textes(categorie)
	if type(texte) == "string" and texte ~= "" then return texte end
	return categorie
end

-- Range les raccourcis des addons par groupe. `liaisons` : la liste du jeu, dans l'ordre,
-- chaque entrée { action = , categorie = , touches = { … } }. Les raccourcis du jeu sont écartés.
-- Dans une catégorie partagée par plusieurs addons (« ADDONS »), chaque intertitre
-- (« HEADER_X », texte dans « BINDING_HEADER_X ») ouvre un groupe à part.
-- Rend une liste de groupes { cle, titre, section, raccourcis = { { action, nom, touches } } },
-- « zant » en premier, puis par ordre alphabétique. `section` : le nom à donner au panneau du
-- jeu pour l'ouvrir au bon endroit.
function R.Regrouper(liaisons, textes)
	local groupes, parCle = {}, {}
	local intertitres = {} -- [categorie] = dernier intertitre rencontré
	for _, liaison in ipairs(liaisons or {}) do
		local action, categorie = liaison.action, liaison.categorie
		if type(action) == "string" and type(categorie) == "string" and not R.EstDuJeu(categorie) then
			if R.EstIntertitre(action) then
				intertitres[categorie] = action:match("^HEADER_(.+)$") or action
			elseif not R.EstPreface(action) then
				local section = R.TitreCategorie(categorie, textes)
				local sous = intertitres[categorie]
				local cle, titre = categorie, section
				if sous then
					cle = categorie .. "\n" .. sous
					local texte = textes("BINDING_HEADER_" .. sous)
					titre = (type(texte) == "string" and texte ~= "") and texte or sous
				end
				local groupe = parCle[cle]
				if not groupe then
					groupe = { cle = cle, titre = titre, section = section, categorie = categorie, raccourcis = {} }
					parCle[cle] = groupe
					groupes[#groupes + 1] = groupe
				end
				local touches = {}
				for _, touche in ipairs(liaison.touches or {}) do
					if type(touche) == "string" and touche ~= "" then touches[#touches + 1] = touche end
				end
				groupe.raccourcis[#groupe.raccourcis + 1] = { action = action, nom = R.NomAction(action, textes), touches = touches }
			end
		end
	end
	table.sort(groupes, function(a, b)
		local za, zb = R.Normaliser(a.titre) == "zant", R.Normaliser(b.titre) == "zant"
		if za ~= zb then return za end
		local na, nb = R.Normaliser(a.titre), R.Normaliser(b.titre)
		if na ~= nb then return na < nb end
		return a.cle < b.cle
	end)
	return groupes
end

-- La liste à afficher : un titre par groupe, puis une ligne par raccourci.
function R.ElementsRaccourcis(groupes)
	local elements = {}
	for _, groupe in ipairs(groupes or {}) do
		elements[#elements + 1] = { sorte = "titre", groupe = groupe }
		for _, raccourci in ipairs(groupe.raccourcis) do
			elements[#elements + 1] = { sorte = "ligne", groupe = groupe, raccourci = raccourci }
		end
	end
	return elements
end

-- Le texte des touches d'un raccourci (« Maj-F ou F8 »), ou nil s'il n'en a aucune.
-- `traduire(touche)` : le nom affichable d'une touche (GetBindingText dans le jeu).
function R.TexteTouches(touches, traduire)
	local morceaux = {}
	for _, touche in ipairs(touches or {}) do
		local texte = traduire and traduire(touche)
		if type(texte) ~= "string" or texte == "" then texte = touche end
		morceaux[#morceaux + 1] = texte
	end
	if #morceaux == 0 then return nil end
	return table.concat(morceaux, " ou ")
end

-- Les touches qui ne font pas un raccourci à elles seules : les modificatrices et les touches
-- que le jeu ignore (Blizzard_SharedXML/BindingUtil.lua:5-26).
R.TOUCHES_IGNOREES = {
	LALT = true, RALT = true, LCTRL = true, RCTRL = true, LSHIFT = true, RSHIFT = true, LMETA = true, RMETA = true,
	ALT = true, CTRL = true, SHIFT = true, META = true, UNKNOWN = true, BUTTON1 = true, BUTTON2 = true,
}

-- La touche avec ses modificatrices, dans l'ordre du jeu : ALT, CTRL, SHIFT, META, puis la
-- touche (BindingUtil.lua:116-140). nil si ce n'est pas une touche utilisable seule.
function R.Accord(touche, alt, ctrl, maj, meta)
	if type(touche) ~= "string" or touche == "" or R.TOUCHES_IGNOREES[touche] then return nil end
	local accord = {}
	if alt then accord[#accord + 1] = "ALT" end
	if ctrl then accord[#accord + 1] = "CTRL" end
	if maj then accord[#accord + 1] = "SHIFT" end
	if meta then accord[#accord + 1] = "META" end
	accord[#accord + 1] = touche
	return table.concat(accord, "-")
end

-- La touche est-elle déjà prise par autre chose ? `actuelle` : l'action qu'elle déclenche en ce
-- moment (GetBindingAction ; « » ou nil si aucune). Rend cette autre action, ou nil.
function R.Conflit(actuelle, action)
	if type(actuelle) ~= "string" or actuelle == "" or actuelle == action then return nil end
	return actuelle
end

-- Les écritures à faire pour donner `nouvelle` comme première touche de `action`, dans l'ordre,
-- comme le fait le jeu (Blizzard_Keybindings.lua:103-110 et 176-188) : on retire les anciennes
-- touches, on pose la nouvelle, on remet la seconde touche si elle existait et n'est pas la même.
-- Chaque étape : { touche, action ou nil (retirer) }.
function R.PlanLier(action, nouvelle, touche1, touche2)
	local etapes = {}
	if touche1 then etapes[#etapes + 1] = { touche1, nil } end
	if touche2 then etapes[#etapes + 1] = { touche2, nil } end
	etapes[#etapes + 1] = { nouvelle, action }
	if touche2 and touche2 ~= nouvelle then etapes[#etapes + 1] = { touche2, action } end
	return etapes
end

-- Les écritures pour enlever toutes les touches d'une action.
function R.PlanDelier(touches)
	local etapes = {}
	for _, touche in ipairs(touches or {}) do etapes[#etapes + 1] = { touche, nil } end
	return etapes
end

-- La phrase qui demande confirmation quand la touche sert déjà.
function R.PhraseConflit(texteTouche, nomAutre)
	return texteTouche .. " est déjà utilisée par : " .. nomAutre .. ". Clique « Confirmer » pour la prendre quand même, ou « Annuler »."
end
