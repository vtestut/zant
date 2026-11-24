-- zant, règles des boutons de minimap : logique pure, aucun appel au jeu. Essayée hors jeu par
-- outils/essais/essai-minimap.lua. Minimap.lua examine les boutons et applique ces règles.
local _, ns = ...

local R = {}
ns.MinimapRegles = R

R.COLONNES_DEFAUT, R.COLONNES_MIN, R.COLONNES_MAX = 4, 1, 8
R.CELLULE = 36 -- un bouton LibDBIcon mesure 31 (LibDBIcon-1.0.lua:483)
R.MARGE = 6
-- Un bouton que son addon replace plus de MAX_REPRISES fois en FENETRE_REPRISES secondes est abandonné.
-- La fenêtre de temps évite d'abandonner un bouton que son addon replace de loin en loin, ce qui est
-- normal (LibDBIcon le replace à chaque « afficher le bouton »).
R.MAX_REPRISES = 5
R.FENETRE_REPRISES = 10

-- Le bouton rond du tiroir : même taille qu'un bouton LibDBIcon.
R.BOUTON = 31

-- Boutons de minimap faits à la main (sans LibDBIcon) par des addons installés : nom du cadre
-- prouvé par le code de l'addon, et nom affiché dans la page.
R.CADRES_CONNUS = {
	{ cadre = "ForeverGoalTrackerMinimapButton", nom = "Forever Goal Tracker" }, -- ForeverGoalTracker/Core.lua:13846
	{ cadre = "LFGForeverMinimapButton", nom = "LFG Forever" },                  -- LFGForever/core/minimap.lua:22 et 234
	{ cadre = "OpenMapMinimapButton", nom = "OpenMap" },                         -- OpenMap/Map/Launcher.lua:59
	-- Les suivants n'existent que si leur addon n'a pas trouvé LibDBIcon (bouton de secours).
	{ cadre = "GearQuestMinimapButton", nom = "GearQuest" },                     -- GearQuestForever/Minimap.lua:298
	{ cadre = "KeepOrTossMinimapButton", nom = "Keep or Toss" },                 -- KeepOrToss/Minimap.lua:50
	{ cadre = "LibDBIcon10_ForeverDungeonJournal", nom = "Forever Dungeon Journal" }, -- ForeverDungeonJournal/Core/Journal.lua:16035
	{ cadre = "LibDBIcon10_TrinketMenu", nom = "Trinket Menu" },                 -- ForeverTrinketMenu/TrinketMenu.lua:509
}

-- Cadres nommés du jeu, sur la minimap ou autour : jamais touchés par la détection.
-- (Les autres éléments du jeu posés sur la minimap n'ont pas de nom global : zoom, bouton
-- d'événement, soleil et lune, suivi. Un cadre sans nom n'est jamais pris, voir BoutonProbable.)
R.BLIZZARD = {
	Minimap = true, MinimapCluster = true, MinimapBackdrop = true, -- Blizzard_Minimap/Mainline/Minimap.xml:3, 56, 101
	ExpansionLandingPageMinimapButton = true,                      -- Minimap.xml:128
	GameTimeFrame = true,                                          -- Blizzard_Minimap/Mainline/GameTime.xml:3
	AddonCompartmentFrame = true,                                  -- Blizzard_Minimap/Camelot/AddonCompartment.xml:3
	TimeManagerClockButton = true,                                 -- Blizzard_TimeManager/Mainline/Blizzard_TimeManager.xml:178
	QueueStatusButton = true,                                      -- Blizzard_QueueStatusFrame/Mainline/QueueStatusFrame.xml:136
}

-- Côté d'un bouton de minimap plausible, et écart toléré entre largeur et hauteur.
R.COTE_MIN, R.COTE_MAX, R.ECART_MAX = 20, 48, 8

-- Détection prudente : cet enfant de la minimap est-il un bouton d'addon ?
-- `info` : { nom = nom global du cadre ou nil, bouton = c'est un Button, largeur = , hauteur = }.
-- On refuse au moindre doute : sans nom (les épingles de carte n'en ont pas, par exemple
-- Books_on_map_Forever/modules/MinimapPins.lua:30), nom du jeu, nom finissant par un chiffre
-- (épingles numérotées), pas un bouton, trop petit, trop grand ou pas carré.
function R.BoutonProbable(info)
	local nom = info.nom
	if type(nom) ~= "string" or nom == "" then return false end
	if not info.bouton then return false end
	if R.BLIZZARD[nom] or nom:find("^MiniMap") or nom:find("^Minimap") or nom:find("^Zant") then return false end
	if nom:find("%d$") then return false end
	local largeur, hauteur = info.largeur, info.hauteur
	if type(largeur) ~= "number" or type(hauteur) ~= "number" then return false end
	if largeur < R.COTE_MIN or largeur > R.COTE_MAX or hauteur < R.COTE_MIN or hauteur > R.COTE_MAX then return false end
	return math.abs(largeur - hauteur) <= R.ECART_MAX
end

-- Texte de l'infobulle du bouton du tiroir. `nombre` : les icônes visibles dans le tiroir
-- (boutons rangés et affichés par leur addon, plus les entrées du menu « Add-ons » du jeu).
function R.InfoBulle(nombre)
	return "zant : boutons rangés (" .. (tonumber(nombre) or 0) .. ")"
end

-- Nombre de colonnes du tiroir, ramené dans les bornes.
function R.Colonnes(valeur)
	valeur = math.floor(tonumber(valeur) or R.COLONNES_DEFAUT)
	if valeur < R.COLONNES_MIN then return R.COLONNES_MIN end
	if valeur > R.COLONNES_MAX then return R.COLONNES_MAX end
	return valeur
end

-- Que faire d'un bouton ? `info` : ce que Minimap.lua a constaté sur le cadre.
--   introuvable, doublon, interdit, pasUnCadre, protege, illisible, sansPosition : booléens
--   laisse : Virgile veut le garder sur la minimap ; abandonne : raison de l'abandon, ou nil
-- Renvoie l'action ("ranger" ou "rendre"), l'état affiché, et la raison s'il y en a une.
function R.Decision(info, enMarche)
	if info.doublon then return "rendre", "refusé", "déjà géré par LibDBIcon" end
	if info.introuvable then return "rendre", "refusé", "cadre introuvable (pas encore créé, ou nom mal écrit)" end
	if info.interdit then return "rendre", "refusé", "cadre interdit aux addons" end
	if info.pasUnCadre then return "rendre", "refusé", "ce n'est pas un bouton d'addon" end
	if info.protege then return "rendre", "refusé", "bouton protégé par le jeu" end
	if not enMarche then return "rendre", "laissé", nil end
	if info.abandonne then return "rendre", "abandonné", info.abandonne end
	if info.laisse then return "rendre", "laissé", nil end
	if info.illisible then return "rendre", "refusé", "position illisible pour l'instant" end
	if info.sansPosition then return "rendre", "refusé", "pas encore placé par son addon" end
	return "ranger", "rangé", nil
end

-- Compte une reprise (zant a dû remettre le bouton dans le tiroir). `compteur` = { n = , depuis = }.
-- Renvoie true quand le bouton est têtu : il faut l'abandonner.
function R.Reprise(compteur, maintenant)
	if not compteur.depuis or maintenant - compteur.depuis > R.FENETRE_REPRISES then
		compteur.depuis, compteur.n = maintenant, 0
	end
	compteur.n = compteur.n + 1
	return compteur.n > R.MAX_REPRISES
end

-- Grille de `nombre` boutons sur `colonnes` colonnes. Renvoie la largeur et la hauteur du panneau,
-- et pour chaque bouton le centre de sa case : x vers la droite, y vers le bas, depuis le coin haut gauche.
function R.Grille(nombre, colonnes)
	colonnes = R.Colonnes(colonnes)
	local largeurEnCases = math.max(1, math.min(colonnes, nombre))
	local lignes = math.max(1, math.ceil(nombre / colonnes))
	local positions = {}
	for i = 1, nombre do
		local colonne, ligne = (i - 1) % colonnes, math.floor((i - 1) / colonnes)
		positions[i] = {
			x = R.MARGE + colonne * R.CELLULE + R.CELLULE / 2,
			y = R.MARGE + ligne * R.CELLULE + R.CELLULE / 2,
		}
	end
	return largeurEnCases * R.CELLULE + 2 * R.MARGE, lignes * R.CELLULE + 2 * R.MARGE, positions
end

---------------------------------------------------------------------------
-- Sens d'ouverture du tiroir
---------------------------------------------------------------------------
R.ECART = 4 -- entre le bouton rond et le tiroir
R.SENS = { "auto", "bas", "haut", "gauche", "droite" }
R.NOMS_SENS = { auto = "automatique", bas = "en bas", haut = "en haut", gauche = "à gauche", droite = "à droite" }
local ORDRE_AUTO = { "bas", "haut", "gauche", "droite" }

-- Le réglage ramené à une valeur connue (« auto » sinon).
function R.Sens(valeur)
	for _, sens in ipairs(R.SENS) do
		if valeur == sens then return sens end
	end
	return "auto"
end

-- Le choix suivant, pour le bouton de la page qui fait défiler les cinq.
function R.SensSuivant(valeur)
	valeur = R.Sens(valeur)
	for i, sens in ipairs(R.SENS) do
		if sens == valeur then return R.SENS[i % #R.SENS + 1] end
	end
end

local function borner(valeur, mini, maxi)
	if maxi < mini then return mini end -- tiroir plus grand que l'écran : collé au bord bas ou gauche
	if valeur < mini then return mini end
	if valeur > maxi then return maxi end
	return valeur
end

-- Où poser le tiroir. `cx`, `cy` : centre du bouton rond ; `largeur`, `hauteur` : taille du tiroir ;
-- `ecranL`, `ecranH` : taille de l'écran ; tout dans les mêmes unités, origine en bas à gauche.
-- Renvoie le côté retenu, puis le décalage (x, y) du centre du tiroir par rapport au centre du bouton.
-- « auto » prend le premier côté où le tiroir tient en entier (bas, haut, gauche, droite), sinon
-- celui où il manque le moins de place. Dans tous les cas le tiroir est ramené dans l'écran.
function R.Placement(sens, cx, cy, largeur, hauteur, ecranL, ecranH)
	local recul = R.BOUTON / 2 + R.ECART
	local cote = R.Sens(sens)
	if cote == "auto" then
		local marge = {
			bas = cy - recul - hauteur, haut = ecranH - cy - recul - hauteur,
			gauche = cx - recul - largeur, droite = ecranL - cx - recul - largeur,
		}
		cote = nil
		for _, candidat in ipairs(ORDRE_AUTO) do
			if marge[candidat] >= 0 then
				cote = candidat
				break
			end
		end
		if not cote then
			cote = ORDRE_AUTO[1]
			for _, candidat in ipairs(ORDRE_AUTO) do
				if marge[candidat] > marge[cote] then cote = candidat end
			end
		end
	end
	local px, py = cx, cy
	if cote == "bas" then
		py = cy - recul - hauteur / 2
	elseif cote == "haut" then
		py = cy + recul + hauteur / 2
	elseif cote == "gauche" then
		px = cx - recul - largeur / 2
	else
		px = cx + recul + largeur / 2
	end
	px = borner(px, largeur / 2, ecranL - largeur / 2)
	py = borner(py, hauteur / 2, ecranH - hauteur / 2)
	return cote, px - cx, py - cy
end

---------------------------------------------------------------------------
-- Menu « Add-ons » du jeu : reconnaître l'addon qui a déjà un bouton dans le tiroir
---------------------------------------------------------------------------
R.CLE_MIN = 6 -- longueur minimale d'un nom pour qu'« être contenu dans l'autre » compte

-- Un texte sans ses codes d'affichage (couleurs, textures, atlas), pour le tri et la comparaison.
function R.TexteNu(texte)
	if type(texte) ~= "string" then return "" end
	texte = texte:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", "")
	return texte
end

-- Clé de comparaison : lettres et chiffres en minuscules, sans le préfixe des boutons LibDBIcon
-- (« LibDBIcon10_ », LibDBIcon-1.0.lua:243) ni le suffixe habituel « MinimapButton ».
function R.Cle(texte)
	local cle = R.TexteNu(texte):lower():gsub("[^%w]", "")
	cle = cle:gsub("^libdbicon10", ""):gsub("minimapbutton$", "")
	return cle
end

-- Deux clés désignent-elles le même addon ? Égales, ou l'une contient l'autre (« trinketmenu » dans
-- « forevertrinketmenu ») à condition que la plus courte soit assez longue pour ne pas être un hasard.
function R.MemeAddon(a, b)
	if a == "" or b == "" then return false end
	if a == b then return true end
	local court, long = a, b
	if #court > #long then court, long = long, court end
	return #court >= R.CLE_MIN and long:find(court, 1, true) ~= nil
end

-- Une entrée du menu (ses clés : titre, dossier de l'addon) a-t-elle déjà un bouton dans le tiroir
-- (`clesBoutons` : les clés de chaque bouton rangé et affiché) ? Au moindre doute : non, on montre les deux.
function R.Doublon(clesEntree, clesBoutons)
	for _, cle in ipairs(clesEntree) do
		for _, autre in ipairs(clesBoutons) do
			if R.MemeAddon(cle, autre) then return true end
		end
	end
	return false
end

-- Identifiant d'une entrée du menu « Add-ons » (distinct des boutons).
function R.IdMenu(texte)
	return "menu:" .. texte
end

---------------------------------------------------------------------------
-- Listes (R.Trier est défini plus bas : il n'est appelé qu'à l'exécution)
---------------------------------------------------------------------------
-- D'où vient une ligne, dit en clair : seulement dans l'infobulle de la ligne, jamais dans la liste.
R.SOURCES = {
	LibDBIcon = "Bouton de minimap de l'addon (LibDBIcon).",
	connu = "Bouton de minimap fait à la main par son addon.",
	["détecté"] = "Bouton trouvé tout seul sur la minimap.",
	liste = "Ajouté par toi (/zant minimap ajouter).",
	menu = "Vient du menu Add-ons du jeu.",
}

-- Les lignes de la page, à partir de la liste du module (Minimap.Liste) : une ligne par addon,
-- triées par nom. Ne sont pas listés : les doublons (l'addon a déjà sa ligne) et les boutons que
-- leur addon cache (rien à ranger). Chaque ligne : { id, nom, entree, bascule, oui, note }.
--   bascule : la ligne a un interrupteur « Dans le tiroir » ; oui : son état
--   note : un mot d'explication quand il y a quelque chose à dire, sinon nil
-- Renvoie les lignes, puis le nombre de boutons cachés par leur addon (non listés).
function R.LignesPage(liste)
	local lignes, caches = {}, 0
	for _, entree in ipairs(liste) do
		local ligne
		if entree.doublon or entree.etat == "doublon" then
			ligne = nil
		elseif entree.cache then
			caches = caches + 1
		elseif entree.source == "menu" then
			ligne = { bascule = true, oui = entree.etat == "menu" }
		elseif entree.etat == "rangé" then
			ligne = { bascule = true, oui = true }
		elseif entree.etat == "laissé" then
			ligne = { bascule = true, oui = false }
		elseif entree.etat == "abandonné" then
			ligne = { bascule = true, oui = false, note = "Son addon le remet sans cesse sur la minimap. Un clic réessaie." }
		else
			ligne = { bascule = false, note = entree.raison }
		end
		if ligne then
			ligne.id, ligne.nom, ligne.entree = entree.id, entree.nom, entree
			lignes[#lignes + 1] = ligne
		end
	end
	return R.Trier(lignes), caches
end

-- Ce que dit l'infobulle d'une ligne de la page : l'origine, puis l'état s'il y a quelque chose à dire.
function R.Details(entree)
	local details = { R.SOURCES[entree.source] or tostring(entree.source or "?") }
	if entree.source == "menu" then
		details[#details + 1] = "Oui : une icône dans le tiroir. Non : pas d'icône dans le tiroir."
	else
		details[#details + 1] = "Oui : rangé dans le tiroir. Non : laissé sur la minimap."
	end
	if entree.raison then details[#details + 1] = entree.raison end
	if (entree.reprises or 0) > 0 then
		details[#details + 1] = "Replacé " .. entree.reprises .. " fois par son addon."
	end
	return details
end

-- La phrase d'état en haut de la page.
function R.Resume(nombre, caches)
	nombre, caches = tonumber(nombre) or 0, tonumber(caches) or 0
	local texte = nombre .. (nombre > 1 and " icônes dans le tiroir." or " icône dans le tiroir.")
	if caches > 0 then
		texte = texte .. " " .. caches .. (caches > 1 and " boutons cachés par leur addon ne sont pas listés."
			or " bouton caché par son addon n'est pas listé.")
	end
	return texte
end

-- Défilement de la liste : la position ramenée entre 0 et le maximum (hauteur du contenu moins
-- hauteur visible, jamais négatif). Renvoie la position, puis le maximum.
function R.Borner(position, contenu, vue)
	local maximum = math.max(0, (tonumber(contenu) or 0) - (tonumber(vue) or 0))
	position = tonumber(position) or 0
	if position < 0 then position = 0 end
	if position > maximum then position = maximum end
	return position, maximum
end

---------------------------------------------------------------------------
-- Fond du tiroir : trois crans d'opacité
---------------------------------------------------------------------------
R.OPACITES = { 0.78, 0.92, 1 }
R.NOMS_OPACITE = { "léger", "sombre", "plein" }
R.OPACITE_DEFAUT = 2

-- Le réglage ramené à un cran connu (le cran par défaut sinon).
function R.Opacite(valeur)
	valeur = tonumber(valeur)
	if not valeur or valeur ~= math.floor(valeur) or valeur < 1 or valeur > #R.OPACITES then return R.OPACITE_DEFAUT end
	return valeur
end

-- Le cran suivant, pour le bouton de la page qui fait défiler les trois.
function R.OpaciteSuivante(valeur)
	return R.Opacite(valeur) % #R.OPACITES + 1
end

-- L'opacité du fond (de 0 à 1) pour ce cran.
function R.AlphaFond(valeur)
	return R.OPACITES[R.Opacite(valeur)]
end

-- Le grain du fond (la texture sombre des fenêtres du jeu, posée par-dessus la couleur unie) : plus
-- le cran est léger, moins il pèse, pour que « léger » reste léger. La couleur unie garde seule
-- l'opacité du cran ; le dernier cran reste donc tout à fait plein.
R.GRAINS = { 0.25, 0.5, 1 }

function R.Grain(valeur)
	return R.GRAINS[R.Opacite(valeur)]
end

---------------------------------------------------------------------------
-- Finition du tiroir : les cases, la case sous la souris, le fondu
---------------------------------------------------------------------------
R.CASE = 34 -- côté d'une case dessinée, dans sa cellule de 36 : un filet de 2 entre deux cases

-- La case sous la souris. `x`, `y` : la souris depuis le coin haut gauche du tiroir (x vers la
-- droite, y vers le bas) ; `nombre` : les cases occupées ; `colonnes` : le réglage.
-- Renvoie le rang de la case (1 = en haut à gauche), ou nil hors de toute case occupée.
function R.CaseSous(x, y, nombre, colonnes)
	if type(x) ~= "number" or type(y) ~= "number" then return nil end
	nombre, colonnes = tonumber(nombre) or 0, R.Colonnes(colonnes)
	local colonne = math.floor((x - R.MARGE) / R.CELLULE)
	local ligne = math.floor((y - R.MARGE) / R.CELLULE)
	if colonne < 0 or ligne < 0 or colonne >= colonnes then return nil end
	local rang = ligne * colonnes + colonne + 1
	if rang > nombre then return nil end
	return rang
end

R.FONDU_OUVERTURE, R.FONDU_FERMETURE = 0.18, 0.12 -- secondes pour un fondu complet

-- Un fondu de l'opacité `de` vers `vers` (0 ou 1), commencé à `debut`. La durée est celle du
-- chemin qui reste : un tiroir rouvert à mi-fermeture ne met pas plus longtemps.
-- Renvoie l'opacité à l'instant `maintenant`, puis true quand le fondu est fini.
function R.Fondu(de, vers, debut, maintenant)
	local duree = (vers > de and R.FONDU_OUVERTURE or R.FONDU_FERMETURE) * math.abs(vers - de)
	if duree <= 0 then return vers, true end
	local part = (maintenant - debut) / duree
	if part >= 1 then return vers, true end
	if part < 0 then part = 0 end
	return de + (vers - de) * part, false
end

-- Trie sur place une liste d'entrées { id = , nom = } par nom, sans tenir compte de la casse.
function R.Trier(liste)
	table.sort(liste, function(a, b)
		local na, nb = a.nom:lower(), b.nom:lower()
		if na ~= nb then return na < nb end
		return a.id < b.id
	end)
	return liste
end

-- Nom de cadre donné par Virgile (« MonAddonMinimapButton », ou « Table.champ ») : sans espace. nil sinon.
function R.NomCadre(texte)
	if type(texte) ~= "string" then return nil end
	return texte:match("^%s*(%S+)%s*$")
end

-- Identifiant d'un cadre ajouté à la main (distinct des noms de LibDBIcon).
function R.IdCadre(nom)
	return "cadre:" .. nom
end

-- Liste « cadres ajoutés à la main ». Renvoient true si la liste a changé.
function R.AjouterNom(liste, nom)
	for _, present in ipairs(liste) do
		if present == nom then return false end
	end
	liste[#liste + 1] = nom
	return true
end

function R.RetirerNom(liste, nom)
	for i, present in ipairs(liste) do
		if present == nom then
			table.remove(liste, i)
			return true
		end
	end
	return false
end
