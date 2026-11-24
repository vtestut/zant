-- zant, règles des profils : logique pure, aucun appel au jeu. Essayée hors jeu par
-- outils/essais/essai-profils.lua. Profils.lua lit et écrit les réglages, puis applique ces règles.
--
-- Une « photo » = une table à plat { [clé] = valeur }, valeur toujours simple (oui/non, nombre ou
-- texte). Une clé = un chapitre, « : », puis le nom du réglage :
--   module:<id>                         module de zant activé ou non
--   cinema:visible:<élément>            « toujours », « survol », « jamais »
--   cinema:situation:<id>:active        se lance tout seul
--   cinema:situation:<id>:effet:<effet> ce que le mode fait
--   cinema:<réglage>                    bandes, délai, flèches, infobulle...
--   carte:<id>  /  carte:taille:<id>    interrupteurs et tailles de la page « Carte et minimap »
--   sources:<id>                        interrupteurs de la page « Infobulles et sacs »
--   tiroir:<réglage>  peche:<réglage>  emotes:<réglage>
-- Le « catalogue » = la liste, dans l'ordre d'application, des réglages que CETTE version sait
-- piloter : { cle, chapitre, libelle, texte = function(valeur), choix = { valeurs permises } }.
-- Une clé d'une photo absente du catalogue (réglage d'une version plus récente, ou disparu) est
-- gardée telle quelle et jamais appliquée.
--
-- Un profil = { nom, icone (un mot de R.ICONES), photo, note (facultative) }.
local _, ns = ...

local R = {}
ns.ProfilsRegles = R

R.MAX = 8         -- profils au plus (la page les montre tous sans défiler)
R.NOM_MAX = 24    -- lettres au plus dans un nom
R.RETOUR = "retour" -- /zant profil retour : revenir aux réglages d'avant

-- Dans l'ordre d'application : les modules d'abord (un réglage du jeu ne se tient que module actif).
R.CHAPITRES = {
	{ id = "module", titre = "Modules de zant", court = "modules" },
	{ id = "cinema", titre = "Mode cinéma", court = "mode cinéma" },
	{ id = "carte", titre = "Carte et minimap", court = "carte et minimap" },
	{ id = "sources", titre = "Infobulles et sacs", court = "infobulles et sacs" },
	{ id = "tiroir", titre = "Tiroir de minimap", court = "tiroir de minimap" },
	{ id = "peche", titre = "Pêche", court = "pêche" },
	{ id = "emotes", titre = "Émotes", court = "émotes" },
}

-- Les icônes proposées pour un profil (la page sait les dessiner) ; un clic passe à la suivante.
R.ICONES = { "balade", "donjon", "peche", "combat", "boss", "discret", "commerce", "quetes", "equipement", "etoile" }
R.ICONE_DEFAUT = "etoile"

function R.Icone(valeur)
	for _, icone in ipairs(R.ICONES) do
		if icone == valeur then return icone end
	end
	return R.ICONE_DEFAUT
end

function R.IconeSuivante(valeur)
	for i, icone in ipairs(R.ICONES) do
		if icone == valeur then return R.ICONES[i % #R.ICONES + 1] end
	end
	return R.ICONES[1]
end

---------------------------------------------------------------------------
-- Valeurs et photos
---------------------------------------------------------------------------
local function simple(valeur)
	local sorte = type(valeur)
	return sorte == "boolean" or sorte == "string" or (sorte == "number" and valeur == valeur)
end
R.Simple = simple

-- Deux valeurs de réglage sont-elles les mêmes ? (Les tailles sont des nombres à virgule.)
function R.Egal(a, b)
	if type(a) ~= type(b) then return false end
	if type(a) == "number" then return math.abs(a - b) < 0.000001 end
	return a == b
end

-- Le chapitre d'une clé : ce qui précède le premier « : ».
function R.Chapitre(cle)
	if type(cle) ~= "string" then return nil end
	return cle:match("^([^:]+):")
end

-- Une copie d'une photo, sans ce qui n'en est pas (clé qui n'est pas un texte, valeur compliquée).
function R.Copier(photo)
	local copie = {}
	if type(photo) ~= "table" then return copie end
	for cle, valeur in pairs(photo) do
		if type(cle) == "string" and simple(valeur) then copie[cle] = valeur end
	end
	return copie
end

function R.Compter(photo)
	local nombre = 0
	for _ in pairs(photo or {}) do nombre = nombre + 1 end
	return nombre
end

-- La photo d'un profil après « Mettre à jour » : les réglages actuels, plus ce que l'ancienne
-- photo savait et qu'on ne peut pas lire en ce moment (addon absent, réglage d'une autre version).
function R.Fusionner(ancienne, actuelle)
	local photo = R.Copier(actuelle)
	for cle, valeur in pairs(R.Copier(ancienne)) do
		if photo[cle] == nil then photo[cle] = valeur end
	end
	return photo
end

-- La valeur est-elle acceptable pour ce réglage, sachant sa valeur actuelle ? Même sorte de
-- valeur, et dans la liste des choix quand il y en a une. Sinon on n'écrit rien.
function R.Acceptable(reglage, valeur, actuelle)
	if not simple(valeur) or type(valeur) ~= type(actuelle) then return false end
	if type(reglage.choix) == "table" then
		for _, choix in ipairs(reglage.choix) do
			if choix == valeur then return true end
		end
		return false
	end
	return true
end

-- La valeur écrite pour le joueur.
function R.TexteValeur(reglage, valeur)
	if valeur == nil then return "?" end
	if reglage and type(reglage.texte) == "function" then
		local texte = reglage.texte(valeur)
		if type(texte) == "string" and texte ~= "" then return texte end
	end
	if type(valeur) == "boolean" then return valeur and "Oui" or "Non" end
	return tostring(valeur)
end

---------------------------------------------------------------------------
-- Comparer
---------------------------------------------------------------------------
-- Ce qui changerait si on amenait les réglages `actuelle` à la photo `cible`.
-- Renvoie : la liste, dans l'ordre du catalogue, de { cle, de, a, reglage } ; puis
-- { inconnus = réglages de la photo que cette version ne connaît pas,
--   illisibles = réglages connus mais introuvables en ce moment (addon absent, module manquant) }.
function R.Differences(cible, actuelle, catalogue)
	local differences, connues = {}, {}
	local ecartes = { inconnus = 0, illisibles = 0 }
	cible, actuelle = cible or {}, actuelle or {}
	for _, reglage in ipairs(catalogue) do
		local cle = reglage.cle
		connues[cle] = true
		local voulue = cible[cle]
		if voulue ~= nil then
			if actuelle[cle] == nil then
				ecartes.illisibles = ecartes.illisibles + 1
			elseif not R.Egal(voulue, actuelle[cle]) then
				differences[#differences + 1] = { cle = cle, de = actuelle[cle], a = voulue, reglage = reglage }
			end
		end
	end
	for cle in pairs(cible) do
		if not connues[cle] then ecartes.inconnus = ecartes.inconnus + 1 end
	end
	return differences, ecartes
end

-- Les réglages ont-ils bougé depuis la photo `reference` ? On ne compare que ce qui se lit des
-- deux côtés : un addon absent aujourd'hui ne compte pas comme un changement.
function R.Modifie(reference, actuelle)
	if type(reference) ~= "table" or type(actuelle) ~= "table" then return false end
	for cle, valeur in pairs(reference) do
		if actuelle[cle] ~= nil and not R.Egal(valeur, actuelle[cle]) then return true end
	end
	return false
end

local function pluriel(nombre, mot)
	return nombre .. " " .. mot .. (nombre > 1 and "s" or "")
end
R.Pluriel = pluriel

local function chapitre(id)
	for _, c in ipairs(R.CHAPITRES) do
		if c.id == id then return c end
	end
	return nil
end

-- Le résumé en une ligne d'une carte : ce que le profil changerait maintenant.
function R.Resume(differences, ecartes)
	local suite = ""
	if ecartes and ecartes.illisibles > 0 then
		suite = " (" .. pluriel(ecartes.illisibles, "réglage") .. " d'un addon absent)"
	end
	if #differences == 0 then return "Ne change rien : ce sont tes réglages actuels." .. suite end
	local parChapitre, ordre = {}, {}
	for _, difference in ipairs(differences) do
		local id = difference.reglage.chapitre
		if not parChapitre[id] then
			parChapitre[id] = 0
			ordre[#ordre + 1] = id
		end
		parChapitre[id] = parChapitre[id] + 1
	end
	local morceaux = {}
	for _, id in ipairs(ordre) do
		local c = chapitre(id)
		morceaux[#morceaux + 1] = (c and c.court or id) .. " (" .. parChapitre[id] .. ")"
	end
	return "Change " .. pluriel(#differences, "réglage") .. " : " .. table.concat(morceaux, ", ") .. "." .. suite
end

-- La liste courte montrée avant d'appliquer : une ligne par changement, `maximum` au plus,
-- puis « ... et N autres ». `inverse` : écrit « valeur du profil → valeur actuelle » (mise à jour).
function R.Lignes(differences, maximum, inverse)
	local lignes = {}
	maximum = maximum or 12
	for i, difference in ipairs(differences) do
		if i > maximum then
			lignes[#lignes + 1] = "... et " .. pluriel(#differences - maximum, "autre") .. "."
			break
		end
		local reglage = difference.reglage
		local de, a = R.TexteValeur(reglage, difference.de), R.TexteValeur(reglage, difference.a)
		if inverse then de, a = a, de end
		lignes[#lignes + 1] = reglage.libelle .. " : " .. de .. " -> " .. a
	end
	return lignes
end

-- Ce qu'on laisse de côté, dit simplement (liste de phrases, vide s'il n'y a rien à dire).
function R.LignesEcartes(ecartes)
	local lignes = {}
	if not ecartes then return lignes end
	if ecartes.illisibles > 0 then
		lignes[#lignes + 1] = pluriel(ecartes.illisibles, "réglage") .. " laissé" .. (ecartes.illisibles > 1 and "s" or "")
			.. " de côté : l'addon concerné n'est pas chargé."
	end
	if ecartes.inconnus > 0 then
		lignes[#lignes + 1] = pluriel(ecartes.inconnus, "réglage") .. " inconnu" .. (ecartes.inconnus > 1 and "s" or "")
			.. " de cette version de zant : gardé" .. (ecartes.inconnus > 1 and "s" or "") .. " dans le profil, pas appliqué" .. (ecartes.inconnus > 1 and "s" or "") .. "."
	end
	return lignes
end

-- La phrase de compte rendu après une application.
function R.Bilan(nom, faits, rates, ecartes)
	local phrase
	if faits == 0 and rates == 0 then
		phrase = "Profil « " .. nom .. " » : rien à changer, tes réglages sont déjà ceux-là."
	else
		phrase = "Profil « " .. nom .. " » appliqué : " .. pluriel(faits, "réglage") .. " changé" .. (faits > 1 and "s" or "") .. "."
	end
	if rates > 0 then
		phrase = phrase .. " " .. pluriel(rates, "réglage") .. " n'" .. (rates > 1 and "ont" or "a") .. " pas pu l'être (voir la page de l'addon concerné)."
	end
	for _, ligne in ipairs(R.LignesEcartes(ecartes)) do phrase = phrase .. " " .. ligne end
	return phrase
end

---------------------------------------------------------------------------
-- Noms et liste des profils
---------------------------------------------------------------------------
-- Un nom présentable : sans « | » (codes de couleur du jeu), espaces ramenés à un seul, pas trop
-- long. nil s'il ne reste rien.
function R.NomPropre(texte)
	if type(texte) ~= "string" then return nil end
	local nom = texte:gsub("|", ""):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
	if nom == "" then return nil end
	-- Coupé en LETTRES, comme la zone de saisie (SetMaxLetters), pas en octets : une lettre
	-- accentuée en prend deux en UTF-8. On avance lettre par lettre (octet de tête : 192 et plus
	-- annonce 2 octets, 224 et plus 3, 240 et plus 4) ; une lettre incomplète en fin de texte tombe.
	local lettres, i = 0, 1
	while i <= #nom do
		local tete = nom:byte(i)
		local long = (tete >= 240 and 4) or (tete >= 224 and 3) or (tete >= 192 and 2) or 1
		if lettres == R.NOM_MAX or i + long - 1 > #nom then
			nom = nom:sub(1, i - 1):gsub(" $", "")
			break
		end
		lettres, i = lettres + 1, i + long
	end
	if nom == "" then return nil end
	return nom
end

local MINUSCULES = {
	["É"] = "é", ["È"] = "è", ["Ê"] = "ê", ["Ë"] = "ë", ["À"] = "à", ["Â"] = "â", ["Î"] = "î", ["Ï"] = "ï",
	["Ô"] = "ô", ["Ù"] = "ù", ["Û"] = "û", ["Ç"] = "ç",
}

-- La forme d'un nom pour les comparaisons : « Pêche », « pêche » et « PÊCHE » sont le même profil.
function R.CleNom(nom)
	nom = R.NomPropre(nom)
	if not nom then return nil end
	nom = nom:lower()
	for majuscule, minuscule in pairs(MINUSCULES) do nom = nom:gsub(majuscule, minuscule) end
	return nom
end

-- Le profil de ce nom : son rang et lui. Nom exact (à la casse près) ; sinon le seul profil dont
-- le nom commence ainsi (/zant profil don). nil si aucun, ou si plusieurs commencent ainsi.
function R.Trouver(liste, nom)
	local cle = R.CleNom(nom)
	if not cle then return nil end
	local rangDebut, nombreDebut = nil, 0
	for i, profil in ipairs(liste) do
		local sienne = R.CleNom(profil.nom)
		if sienne == cle then return i, profil end
		if sienne and sienne:sub(1, #cle) == cle then
			rangDebut, nombreDebut = i, nombreDebut + 1
		end
	end
	if nombreDebut == 1 then return rangDebut, liste[rangDebut] end
	return nil
end

local function nomPris(liste, nom, saufRang)
	local cle = R.CleNom(nom)
	for i, profil in ipairs(liste) do
		if i ~= saufRang and R.CleNom(profil.nom) == cle then return true end
	end
	return false
end

-- Un nom libre à partir de `base` : « Balade », puis « Balade 2 », « Balade 3 »...
function R.NomLibre(liste, base)
	base = R.NomPropre(base) or "Mon profil"
	if not nomPris(liste, base) then return base end
	for i = 2, R.MAX + 2 do
		local nom = base .. " " .. i
		if not nomPris(liste, nom) then return nom end
	end
	return base
end

-- Ajoute un profil. Renvoie le profil, ou nil et la raison dite au joueur.
function R.Creer(liste, nom, icone, photo, note)
	nom = R.NomPropre(nom)
	if not nom then return nil, "Il faut un nom." end
	if R.CleNom(nom) == R.RETOUR then return nil, "Ce nom est réservé (/zant profil retour revient aux réglages d'avant)." end
	if nomPris(liste, nom) then return nil, "Un profil s'appelle déjà « " .. nom .. " »." end
	if #liste >= R.MAX then return nil, "Il y a déjà " .. R.MAX .. " profils : supprimes-en un d'abord." end
	local profil = { nom = nom, icone = R.Icone(icone), photo = R.Copier(photo), note = type(note) == "string" and note or nil }
	liste[#liste + 1] = profil
	return profil
end

-- Renomme le profil de rang `rang`. Renvoie le nouveau nom, ou nil et la raison.
function R.Renommer(liste, rang, nom)
	local profil = liste[rang]
	if not profil then return nil, "Ce profil n'existe plus." end
	nom = R.NomPropre(nom)
	if not nom then return nil, "Il faut un nom." end
	if R.CleNom(nom) == R.RETOUR then return nil, "Ce nom est réservé (/zant profil retour revient aux réglages d'avant)." end
	if nomPris(liste, nom, rang) then return nil, "Un profil s'appelle déjà « " .. nom .. " »." end
	profil.nom = nom
	return nom
end

function R.Supprimer(liste, rang)
	if not liste[rang] then return nil end
	return table.remove(liste, rang)
end

-- Remet d'aplomb ce qui est enregistré : une liste de profils valables (un nom, une photo), des
-- noms tous différents. Ce qu'une version plus récente aurait ajouté à un profil reste en place.
-- Renvoie le nombre de profils retirés.
function R.Nettoyer(donnees)
	if type(donnees.liste) ~= "table" then donnees.liste = {} end
	local gardes, retires = {}, 0
	for _, profil in ipairs(donnees.liste) do
		local nom = type(profil) == "table" and R.NomPropre(profil.nom) or nil
		-- Au-delà de R.MAX la page n'a plus de carte : le profil serait là sans pouvoir être vu.
		if nom and type(profil.photo) == "table" and not nomPris(gardes, nom) and #gardes < R.MAX then
			profil.nom = nom
			profil.icone = R.Icone(profil.icone)
			profil.photo = R.Copier(profil.photo)
			-- La page écrit la note telle quelle : autre chose qu'un texte y lèverait une erreur.
			if type(profil.note) ~= "string" then profil.note = nil end
			gardes[#gardes + 1] = profil
		else
			retires = retires + 1
		end
	end
	donnees.liste = gardes
	if type(donnees.dernier) ~= "table" or type(donnees.dernier.nom) ~= "string" or type(donnees.dernier.photo) ~= "table" then
		donnees.dernier = nil
	end
	if type(donnees.avant) ~= "table" or type(donnees.avant.photo) ~= "table" then donnees.avant = nil end
	return retires
end

---------------------------------------------------------------------------
-- Les trois profils d'exemple
---------------------------------------------------------------------------
-- Chacun part de la photo des réglages actuels, avec quelques différences. `pourquoi` est dit au
-- joueur avant la création. Une différence qui porte sur un réglage illisible en ce moment
-- (module absent) est simplement sautée.
R.EXEMPLES = {
	{
		nom = "Balade", icone = "balade",
		note = "Pour voyager en regardant le paysage.",
		changements = {
			{ cle = "module:situations", valeur = true, pourquoi = "le mode cinéma est activé" },
			{ cle = "cinema:situation:voyage:active", valeur = true, pourquoi = "il se lance tout seul avec la marche automatique" },
			{ cle = "cinema:visible:minimap", valeur = "survol", pourquoi = "la minimap revient quand la souris passe dessus" },
			{ cle = "cinema:visible:chat", valeur = "survol", pourquoi = "le chat aussi" },
		},
	},
	{
		nom = "Donjon", icone = "donjon",
		note = "Pour jouer en groupe sans surprise.",
		changements = {
			{ cle = "cinema:situation:voyage:active", valeur = false, pourquoi = "le mode cinéma ne se lance jamais tout seul" },
			{ cle = "cinema:situation:absent:active", valeur = false },
			{ cle = "cinema:visible:joueur", valeur = "toujours", pourquoi = "si tu l'allumes, ton portrait, ta cible et tes buffs restent affichés" },
			{ cle = "cinema:visible:cible", valeur = "toujours" },
			{ cle = "cinema:visible:auras", valeur = "toujours" },
			{ cle = "emotes:declencheur:boss", valeur = true, pourquoi = "une émote de victoire est proposée après un boss" },
			{ cle = "module:peche", valeur = false, pourquoi = "la touche de pêche est mise de côté" },
		},
	},
	{
		nom = "Pêche", icone = "peche",
		note = "Pour pêcher tranquille.",
		changements = {
			{ cle = "module:peche", valeur = true, pourquoi = "la touche de pêche est activée" },
			{ cle = "peche:son", valeur = true, pourquoi = "le son du bouchon est monté et le butin ramassé tout seul" },
			{ cle = "peche:ramassage", valeur = true },
			{ cle = "cinema:situation:voyage:active", valeur = false, pourquoi = "le mode cinéma ne se lance pas tout seul" },
			{ cle = "cinema:visible:sacs", valeur = "survol", pourquoi = "s'il est allumé, les sacs reviennent au survol pour voir tes prises" },
		},
	},
}

-- La photo d'un exemple à partir des réglages actuels, et les explications de ce qui y diffère
-- vraiment (une différence déjà en place n'est pas répétée).
function R.Exemple(photo, exemple)
	local nouvelle, raisons = R.Copier(photo), {}
	for _, changement in ipairs(exemple.changements) do
		local actuelle = nouvelle[changement.cle]
		if actuelle ~= nil and type(actuelle) == type(changement.valeur) then
			nouvelle[changement.cle] = changement.valeur
			if changement.pourquoi then raisons[#raisons + 1] = changement.pourquoi end
		end
	end
	return nouvelle, raisons
end

-- Les exemples qui restent à créer (ceux dont le nom n'est pas déjà pris), dans la limite des places.
function R.ExemplesManquants(liste)
	local manquants = {}
	for _, exemple in ipairs(R.EXEMPLES) do
		if not nomPris(liste, exemple.nom) and #liste + #manquants < R.MAX then manquants[#manquants + 1] = exemple end
	end
	return manquants
end
