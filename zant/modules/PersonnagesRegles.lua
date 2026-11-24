-- zant, « Mes personnages », règles : logique pure. Aucun appel au jeu ici, tout est vérifiable
-- hors du jeu (outils/essais/essai-personnages.lua).
--
-- Les fiches vivent dans ZantDB.personnages (compte), une par personnage :
--   [clé] = { nom, royaume, classe, classeJeton, race, raceJeton, faction, factionNom,
--             niveau, xp, xpMax, repos, cuivre, zone, objets, metiers = { { nom, rang, max } },
--             joue, joueLe, premier, vu }
-- `vu` : heure serveur du dernier relevé sûr ; `premier` : heure de la création de la fiche.
-- `joue` : temps de jeu total en secondes, noté seulement quand le jeu l'annonce (/played).
-- Un champ que le jeu n'a pas su donner reste absent : la page écrit alors « ? » ou rien.
--
-- Les valeurs reçues ici sont déjà lisibles : le module écarte les valeurs secrètes avant.
local _, ns = ...

local R = {}
ns.PersonnagesRegles = R

-- Tris proposés par la page, et le sens de départ de chacun (true = du plus grand au plus petit).
R.TRIS = { "visite", "niveau", "or", "nom" }
local GRAND_DABORD = { visite = true, niveau = true, ["or"] = true, nom = false }

local TEXTES = { "nom", "royaume", "classe", "classeJeton", "race", "raceJeton", "faction", "factionNom", "zone" }
local NOMBRES = { "xpMax", "repos", "objets" }

local function nombre(valeur)
	if type(valeur) == "number" then return valeur end
	return nil
end

local function texte(valeur)
	if type(valeur) == "string" and valeur ~= "" then return valeur end
	return nil
end

---------------------------------------------------------------------------
-- Clés
---------------------------------------------------------------------------

-- Sans identifiant du jeu : le nom et le royaume.
function R.CleDeSecours(nom, royaume)
	nom = texte(nom)
	if not nom then return nil end
	return "nom:" .. nom .. "@" .. (texte(royaume) or "?")
end

-- La clé d'un personnage : son identifiant du jeu s'il est lisible, sinon nom et royaume.
function R.Cle(guid, nom, royaume)
	return texte(guid) or R.CleDeSecours(nom, royaume)
end

-- La clé d'une fiche déjà rangée qui porte ce nom et ce royaume, ou nil. Sert quand l'identifiant
-- du jeu est illisible : on retrouve la fiche existante au lieu d'en créer une seconde.
function R.CleConnue(personnages, nom, royaume)
	nom, royaume = texte(nom), texte(royaume)
	if not nom or type(personnages) ~= "table" then return nil end
	local trouvee
	for cle, fiche in pairs(personnages) do
		if type(fiche) == "table" and fiche.nom == nom and texte(fiche.royaume) == royaume then
			-- À égalité (ne devrait pas arriver), la plus petite clé : le choix ne dépend pas de l'ordre de pairs.
			if not trouvee or tostring(cle) < tostring(trouvee) then trouvee = cle end
		end
	end
	return trouvee
end

-- La fiche rangée sous `cle`, créée au besoin. Si une fiche existait sous la clé de secours
-- (identifiant illisible lors d'une visite précédente), elle est reprise sous la bonne clé.
function R.Fiche(personnages, cle, cleDeSecours)
	if type(personnages[cle]) ~= "table" then
		local ancienne = cleDeSecours and cleDeSecours ~= cle and personnages[cleDeSecours]
		if type(ancienne) == "table" then
			personnages[cle] = ancienne
			personnages[cleDeSecours] = nil
		else
			personnages[cle] = {}
		end
	end
	return personnages[cle]
end

---------------------------------------------------------------------------
-- Relevés
---------------------------------------------------------------------------

-- Range un relevé dans la fiche. Renvoie true, ou false et la raison si le relevé est refusé.
-- Règles :
--  * une valeur absente du relevé n'efface jamais celle de la fiche ;
--  * « 0 cuivre et 0 XP » alors que la fiche avait autre chose : c'est ce que le jeu rend quand
--    il se ferme (docs/journal.md, 23/11/2026). Le relevé entier est refusé, la date de visite aussi ;
--  * un niveau ne recule pas (le jeu peut rendre un ancien niveau en se fermant).
function R.Noter(fiche, releve, maintenant)
	local cuivre, xp = nombre(releve.cuivre), nombre(releve.xp)
	if cuivre == 0 and xp == 0 and ((nombre(fiche.cuivre) or 0) ~= 0 or (nombre(fiche.xp) or 0) ~= 0) then
		return false, "zéro"
	end
	for _, champ in ipairs(TEXTES) do
		local valeur = texte(releve[champ])
		if valeur then fiche[champ] = valeur end
	end
	for _, champ in ipairs(NOMBRES) do
		local valeur = nombre(releve[champ])
		if valeur then fiche[champ] = valeur end
	end
	if cuivre then fiche.cuivre = cuivre end
	if xp then fiche.xp = xp end
	local niveau = nombre(releve.niveau)
	if niveau and niveau > (nombre(fiche.niveau) or 0) then fiche.niveau = niveau end
	-- Les métiers : la liste entière est remplacée, mais une liste vide (le jeu ne l'a pas encore
	-- chargée) ne remplace rien.
	if type(releve.metiers) == "table" and #releve.metiers > 0 then fiche.metiers = releve.metiers end
	maintenant = nombre(maintenant)
	if maintenant then
		fiche.vu = maintenant
		if not nombre(fiche.premier) then fiche.premier = maintenant end
	end
	return true
end

-- Le temps de jeu total, quand le jeu l'annonce.
function R.NoterTempsJoue(fiche, secondes, maintenant)
	secondes = nombre(secondes)
	if not secondes or secondes <= 0 then return false end
	fiche.joue = secondes
	fiche.joueLe = nombre(maintenant)
	return true
end

-- Retire une fiche. Le personnage en jeu ne s'oublie pas (il reviendrait au relevé suivant).
function R.Oublier(personnages, cle, cleCourante)
	if cle == nil or cle == cleCourante or type(personnages[cle]) ~= "table" then return false end
	personnages[cle] = nil
	return true
end

---------------------------------------------------------------------------
-- Liste et totaux
---------------------------------------------------------------------------
local function valeurDeTri(fiche, tri)
	if tri == "niveau" then
		local niveau = nombre(fiche.niveau)
		if not niveau then return nil end
		return niveau + math.min(R.PartXP(fiche) or 0, 0.999)
	elseif tri == "or" then
		return nombre(fiche.cuivre)
	elseif tri == "nom" then
		local nom = texte(fiche.nom)
		return nom and nom:lower() or nil
	end
	return nombre(fiche.vu)
end

-- Les fiches en liste triée : { { cle = , fiche = }, ... }.
-- `tri` : « visite » (défaut), « niveau », « or » ou « nom ». `inverse` : sens contraire du sens
-- de départ. Une valeur inconnue va toujours à la fin. À égalité : par nom, puis par clé.
function R.Liste(personnages, tri, inverse)
	if GRAND_DABORD[tri] == nil then tri = "visite" end
	local grandDabord = GRAND_DABORD[tri]
	if inverse then grandDabord = not grandDabord end
	local liste = {}
	for cle, fiche in pairs(personnages or {}) do
		if type(fiche) == "table" then
			liste[#liste + 1] = { cle = cle, fiche = fiche, valeur = valeurDeTri(fiche, tri), nom = (texte(fiche.nom) or ""):lower() }
		end
	end
	table.sort(liste, function(a, b)
		if a.valeur ~= b.valeur then
			if a.valeur == nil then return false end
			if b.valeur == nil then return true end
			if grandDabord then return a.valeur > b.valeur end
			return a.valeur < b.valeur
		end
		if a.nom ~= b.nom then return a.nom < b.nom end
		return tostring(a.cle) < tostring(b.cle)
	end)
	for _, element in ipairs(liste) do element.valeur, element.nom = nil, nil end
	return liste
end

-- Le sens de départ d'un tri : true = du plus grand au plus petit.
function R.GrandDabord(tri)
	return GRAND_DABORD[tri] == true
end

-- Les totaux du compte : { personnages = , cuivre = , sansOr = (fiches à l'or inconnu),
-- niveaux = (somme), plusHaut = fiche du plus haut niveau ou nil, plusRiche = fiche ou nil }.
function R.Totaux(personnages)
	local total = { personnages = 0, cuivre = 0, sansOr = 0, niveaux = 0 }
	for _, element in ipairs(R.Liste(personnages, "nom")) do
		local fiche = element.fiche
		total.personnages = total.personnages + 1
		local cuivre, niveau = nombre(fiche.cuivre), nombre(fiche.niveau)
		if cuivre then
			total.cuivre = total.cuivre + cuivre
			if not total.plusRiche or cuivre > total.plusRiche.cuivre then total.plusRiche = fiche end
		else
			total.sansOr = total.sansOr + 1
		end
		if niveau then
			total.niveaux = total.niveaux + niveau
			if not total.plusHaut or niveau > total.plusHaut.niveau then total.plusHaut = fiche end
		end
	end
	return total
end

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------
local function pluriel(n, mot)
	return n .. " " .. mot .. (n > 1 and "s" or "")
end

-- « à l'instant », « il y a 5 minutes », « il y a 3 heures », « hier », « il y a 3 jours »,
-- « il y a 2 mois », « il y a 1 an ». Date inconnue : nil.
function R.IlYA(maintenant, vu)
	maintenant, vu = nombre(maintenant), nombre(vu)
	if not maintenant or not vu then return nil end
	local ecart = math.max(maintenant - vu, 0)
	if ecart < 60 then return "à l'instant" end
	if ecart < 3600 then return "il y a " .. pluriel(math.floor(ecart / 60), "minute") end
	if ecart < 86400 then return "il y a " .. pluriel(math.floor(ecart / 3600), "heure") end
	local jours = math.floor(ecart / 86400)
	if jours == 1 then return "hier" end
	if jours < 60 then return "il y a " .. jours .. " jours" end
	if jours < 730 then return "il y a " .. math.floor(jours / 30) .. " mois" end
	return "il y a " .. pluriel(math.floor(jours / 365), "an")
end

-- La part du niveau déjà parcourue (0 à 1), ou nil si elle ne se calcule pas.
function R.PartXP(fiche)
	local xp, maximum = nombre(fiche.xp), nombre(fiche.xpMax)
	if not xp or not maximum or maximum <= 0 then return nil end
	return math.min(math.max(xp / maximum, 0), 1)
end

-- L'expérience reposée, en part du niveau (peut dépasser 1), ou nil s'il n'y en a pas.
function R.PartRepos(fiche)
	local repos, maximum = nombre(fiche.repos), nombre(fiche.xpMax)
	if not repos or repos <= 0 or not maximum or maximum <= 0 then return nil end
	return repos / maximum
end

-- Le texte de la barre d'expérience : « 45 % », « 45 % (repos +30 %) », « ? ».
function R.TexteXP(fiche)
	local part = R.PartXP(fiche)
	if not part then return "?" end
	local ecrit = ("%d %%"):format(math.floor(part * 100))
	local repos = R.PartRepos(fiche)
	if repos then ecrit = ecrit .. (" (repos +%d %%)"):format(math.floor(repos * 100 + 0.5)) end
	return ecrit
end

-- Les métiers sur une ligne : « Herboristerie 120, Alchimie 95 ». Aucun : nil.
function R.TexteMetiers(metiers)
	if type(metiers) ~= "table" then return nil end
	local morceaux = {}
	for _, metier in ipairs(metiers) do
		if type(metier) == "table" and texte(metier.nom) then
			local rang = nombre(metier.rang)
			morceaux[#morceaux + 1] = metier.nom .. (rang and (" " .. rang) or "")
		end
	end
	if #morceaux == 0 then return nil end
	return table.concat(morceaux, ", ")
end

-- Un temps de jeu : « 3 j 4 h », « 5 h 12 », « 12 min ».
function R.TempsJoue(secondes)
	secondes = nombre(secondes)
	if not secondes or secondes <= 0 then return nil end
	local minutes = math.floor(secondes / 60)
	if minutes < 60 then return minutes .. " min" end
	local heures = math.floor(minutes / 60)
	if heures < 24 then return ("%d h %02d"):format(heures, minutes % 60) end
	return ("%d j %d h"):format(math.floor(heures / 24), heures % 24)
end
