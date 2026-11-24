-- zant, règles de pêche : logique pure, aucun appel au jeu. Essayée hors jeu par
-- outils/essais/essai-peche.lua. Peche.lua lit l'état du jeu et applique ces règles.
local _, ns = ...

local R = {}
ns.PecheRegles = R

-- Rangs du sort Pêche, du plus haut au plus bas. 7620 prouvé par la sonde ; les autres
-- rangs vanilla sont cités par SBF (Libs/GECLoot-1.0/GECLoot-1.0.lua:64-68).
R.RANGS = { 18248, 7732, 7731, 7620 }

-- Délai d'inactivité (secondes) après lequel le « mode pêche » rend les réglages du jeu.
R.DELAI_DEFAUT, R.DELAI_MIN, R.DELAI_MAX, R.DELAI_PAS = 60, 15, 600, 15

-- Si la fin de la canalisation n'arrive jamais (événement illisible), la touche est rendue
-- au lancer après ce délai. Plus long que n'importe quelle canalisation de pêche.
R.SECOURS_CANAL = 45

-- Retour de « relever » à « lancer » : on attend que la touche soit relâchée, au plus
-- ATTENTE_MAX essais espacés de ATTENTE_PAS secondes.
R.ATTENTE_PAS, R.ATTENTE_MAX = 0.1, 20

-- Un même message d'empêchement au plus une fois toutes les N secondes.
R.INTERVALLE_MESSAGES = 10

-- Réglages du jeu tenus pendant le mode pêche : { cvar, valeur }.
R.CIBLAGE = {
	{ "SoftTargetInteract", "3" },
	{ "SoftTargetInteractRange", "60" },
}
R.SON = {
	{ "Sound_EnableSFX", "1" },
	{ "Sound_SFXVolume", "1" },
	{ "Sound_MusicVolume", "0" },
	{ "Sound_AmbienceVolume", "0" },
}

local estRang = {}
for _, id in ipairs(R.RANGS) do estRang[id] = true end

function R.EstPeche(spellID)
	return estRang[spellID] == true
end

-- `estConnu(spellID)` renvoie true si le personnage connaît ce rang. Renvoie le plus haut rang connu, ou nil.
function R.RangConnu(estConnu)
	for _, id in ipairs(R.RANGS) do
		if estConnu(id) == true then return id end
	end
	return nil
end

function R.EstCanne(classe, sousClasse, classeArme, sousClasseCanne)
	return classe ~= nil and sousClasse ~= nil and classe == classeArme and sousClasse == sousClasseCanne
end

-- etat : { rang = id ou nil, canne, combat, monte, nage, bouge } ; true, false, ou nil si illisible.
-- sansCanne = true : on a cherché une canne dans les sacs et il n'y en a pas.
-- Renvoie nil si on peut lancer, sinon un code et un texte. Un état illisible empêche : dans le doute, rien.
function R.Empechement(etat)
	if not etat.rang then return "sort", "ce personnage ne connaît pas la pêche." end
	if etat.combat ~= false then return "combat", "pas en combat." end
	if etat.canne == false and etat.sansCanne then return "sanscanne", "pas de canne à pêche, ni en main ni dans les sacs." end
	if etat.canne ~= true then return "canne", "il faut une canne à pêche en main." end
	if etat.monte ~= false then return "monte", "pas sur une monture." end
	if etat.nage ~= false then return "nage", "pas en nageant." end
	if etat.bouge ~= false then return "bouge", "il faut être immobile." end
	return nil
end

-- Ce que la touche doit faire. etat : { actif, combat, rang, touches = nombre, canalisation }.
-- "lancer" (clic sur le bouton sécurisé), "relever" (action INTERACTTARGET), ou nil (touche rendue au jeu).
function R.Liaison(etat)
	if not etat.actif or etat.combat or not etat.rang or (etat.touches or 0) == 0 then return nil end
	if etat.canalisation then return "relever" end
	return "lancer"
end

-- Le bouton sécurisé agit à l'appui ou au relâchement selon ActionButtonUseKeyDown :
-- il doit recevoir exactement ce clic-là, sinon le lancer est perdu.
function R.Clics(aLAppui)
	return aLAppui and "AnyDown" or "AnyUp"
end

function R.Delai(valeur)
	valeur = tonumber(valeur) or R.DELAI_DEFAUT
	if valeur < R.DELAI_MIN then return R.DELAI_MIN end
	if valeur > R.DELAI_MAX then return R.DELAI_MAX end
	return valeur
end

-- "SHIFT-F" -> "F" ; "CTRL--" -> "-" ; "F6" -> "F6". Pour lire si la touche est physiquement tenue.
function R.BaseTouche(touche)
	if type(touche) ~= "string" or touche == "" then return nil end
	if touche:sub(-1) == "-" then return "-" end
	return touche:match("[^-]+$")
end

-- Identité d'une pose de liaisons : même action sur les mêmes touches = rien à refaire.
function R.Signature(action, touches)
	if not action then return "" end
	return action .. ":" .. table.concat(touches, "|")
end

---------------------------------------------------------------------------
-- Canne et arme : la touche de pêche équipe la canne, la touche « reprendre mon arme »
-- (liaison à part, clic droit du même bouton) remet l'arme retenue
---------------------------------------------------------------------------
-- Par quelle commande remettre une arme en main : true = « /equipslot emplacement sac case »,
-- false = « /equip sac case ». La main droite passe par /equip, le chemin même qui équipe la
-- canne (le seul validé en jeu), tant que le jeu ne peut poser l'arme qu'en main droite :
-- `droiteLibre` = la main droite tient la canne (à deux mains) ou rien. Dans les autres cas
-- l'emplacement est imposé, si la commande existe sur ce client.
function R.RepriseParEmplacement(main, droiteLibre, aCommandeEmplacement)
	if not aCommandeEmplacement then return false end
	if main == "droite" and droiteLibre then return false end
	return true
end

-- Texte d'une macro sur une ligne, pour le relevé.
function R.MacroEnLigne(texte)
	return (tostring(texte):gsub("\n", " ; "))
end

-- La touche doit-elle équiper la canne ? Seulement si on sait lire qu'elle n'est pas en main
-- (false, pas nil), hors combat, et si le personnage sait pêcher.
function R.DoitEquiper(etat)
	return etat.rang ~= nil and etat.combat == false and etat.canne == false
end

-- cannes : liste de { id, sac, case }. Renvoie celle d'identifiant `idPrefere` (la dernière
-- utilisée) si elle est là, sinon la première, sinon nil.
function R.ChoisirCanne(cannes, idPrefere)
	for _, canne in ipairs(cannes) do
		if idPrefere and canne.id == idPrefere then return canne end
	end
	return cannes[1]
end

-- Ce qui est en main avant d'équiper la canne. droite, gauche : { id, lien }, false (main vide)
-- ou nil (illisible). Renvoie la mémoire à garder, ou nil s'il ne faut rien retenir
-- (lecture impossible, ou deux mains vides : on garde alors la mémoire précédente).
function R.ArmesAMemoriser(droite, gauche)
	if droite == nil or gauche == nil then return nil end
	if droite == false and gauche == false then return nil end
	return { droite = droite, gauche = gauche }
end

-- Suivi continu : à chaque changement d'équipement, les mains sont relues un peu plus tard
-- (les deux mains d'un même échange arrivent en deux événements).
R.SUIVI_DELAI = 0.5

-- Ce qu'il faut retenir quand l'équipement change, pour que « la dernière arme que j'avais en
-- main » soit toujours vraie. memo : la mémoire actuelle ; droite, gauche : comme ci-dessus ;
-- canne : true si la main droite tient une canne, false sinon, nil si c'est illisible.
-- Renvoie la nouvelle mémoire, ou nil s'il ne faut rien changer :
--   * canne en main ou lecture impossible ;
--   * deux mains vides ;
--   * reprise en cours : l'arme retenue est revenue en main droite et la main gauche retenue
--     n'est pas encore là (le jeu l'a refusée, ou elle arrive) ; l'oublier casserait la reprise.
function R.ArmesASuivre(memo, droite, gauche, canne)
	if canne ~= false then return nil end
	local nouvelle = R.ArmesAMemoriser(droite, gauche)
	if not nouvelle then return nil end
	if type(memo) == "table" and type(memo.droite) == "table" and type(memo.gauche) == "table"
		and gauche == false and type(droite) == "table" and droite.id == memo.droite.id then
		return nil
	end
	return nouvelle
end

local function memeMain(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return (a or false) == (b or false) end
	return a.id == b.id and a.lien == b.lien
end

-- Deux mémoires disent-elles la même chose ? (pour ne rien réécrire ni réafficher sans raison)
function R.MemesArmes(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then return a == b end
	return memeMain(a.droite, b.droite) and memeMain(a.gauche, b.gauche)
end

-- Pourquoi un objet retenu n'a pas été trouvé dans les sacs. sacs : comme R.TrouverDansSacs ;
-- complet : false si une partie des sacs était illisible. Renvoie un code et un texte.
function R.RaisonAbsence(sacs, id, complet)
	for _, objet in ipairs(sacs) do
		if objet.id == id and objet.verrou then
			return "verrou", "verrouillé dans le sac, réessayez dans un instant"
		end
	end
	if not complet then return "illisible", "sacs illisibles pour l'instant, réessayez" end
	return "absent", "plus dans les sacs : vendu, détruit ou à la banque"
end

-- memo : { droite = { id, lien } ou false, gauche = idem } ; enMain : { droite = id ou nil, gauche = id ou nil }.
-- Renvoie nil si rien n'est mémorisé, sinon la liste de ce qui n'est pas encore en main :
-- { { main = "droite" ou "gauche", id, lien } }, la main droite d'abord.
function R.ArmesAReprendre(memo, enMain)
	if type(memo) ~= "table" then return nil end
	local liste = {}
	for _, main in ipairs({ "droite", "gauche" }) do
		local arme = memo[main]
		if type(arme) == "table" and arme.id and enMain[main] ~= arme.id then
			liste[#liste + 1] = { main = main, id = arme.id, lien = arme.lien }
		end
	end
	if #liste == 0 and not (type(memo.droite) == "table" or type(memo.gauche) == "table") then return nil end
	return liste
end

-- sacs : liste de { sac, case, id, lien, verrou }. Cherche l'objet `id`, de préférence l'exemplaire
-- de même lien ; à défaut n'importe quel exemplaire de même identifiant (le lien lu dans un sac
-- peut différer de celui lu en main : niveau, suffixe). `pris` : emplacements déjà choisis
-- ("sac:case"), complété ici. nil si introuvable.
function R.TrouverDansSacs(sacs, id, lien, pris)
	local trouve
	for _, objet in ipairs(sacs) do
		local cle = objet.sac .. ":" .. objet.case
		if objet.id == id and not objet.verrou and not pris[cle] then
			if lien and objet.lien == lien then
				trouve = objet
				break
			end
			trouve = trouve or objet
		end
	end
	if trouve then pris[trouve.sac .. ":" .. trouve.case] = true end
	return trouve
end

-- Texte de macro : une ligne par objet. objets : { { sac, case, emplacement = 16, 17 ou nil } }.
-- « /equip sac case » et « /equipslot emplacement sac case » : le jeu retrouve lui-même le lien
-- de l'exemplaire rangé là (Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:1212-1226 ;
-- ordre des arguments : Blizzard_ChatFrameBase/Shared/SlashCommands.lua:420-445).
-- Sans `commandeEmplacement`, tout passe par « /equip ».
function R.MacroEquiper(commandeEquiper, commandeEmplacement, objets)
	local lignes = {}
	for _, objet in ipairs(objets) do
		if objet.emplacement and commandeEmplacement then
			lignes[#lignes + 1] = commandeEmplacement .. " " .. objet.emplacement .. " " .. objet.sac .. " " .. objet.case
		else
			lignes[#lignes + 1] = commandeEquiper .. " " .. objet.sac .. " " .. objet.case
		end
	end
	return table.concat(lignes, "\n")
end

-- "|cff...|Hitem:...|h[Épée courte]|h|r" -> "Épée courte". `defaut` si le lien est absent.
function R.NomLien(lien, defaut)
	local nom = type(lien) == "string" and lien:match("%[(.-)%]") or nil
	return nom or defaut
end

---------------------------------------------------------------------------
-- Relevé de diagnostic (mode debug) : ce que zant croyait à chaque appui
---------------------------------------------------------------------------
R.JOURNAL_MAX = 300   -- lignes gardées dans les réglages
R.JOURNAL_PAS = 0.05  -- secondes entre deux lectures de la touche pendant la canalisation
R.JOURNAL_AFFICHE = 20

-- Ajoute une ligne et borne la taille : les plus vieilles partent.
function R.Noter(journal, ligne, max)
	journal[#journal + 1] = ligne
	while #journal > max do table.remove(journal, 1) end
end

-- Sorte de cible d'après son identifiant : "aucune", "objet" (le bouchon est un objet du décor,
-- identifiant « GameObject-... »), ou le type en clair ("Creature", "Player"...).
-- On ne garde jamais l'identifiant lui-même.
function R.SorteGUID(guid)
	if type(guid) ~= "string" or guid == "" then return "aucune" end
	local sorte = guid:match("^(%a+)")
	if sorte == "GameObject" then return "objet" end
	return sorte or "inconnue"
end

-- Front montant : la touche doit avoir été vue relâchée avant qu'un appui compte (l'appui du
-- lancer est souvent encore tenu quand la canalisation commence).
-- veille : { prete = bool } gardé par l'appelant. Renvoie true à chaque nouvel appui.
function R.NouvelAppui(veille, tenue)
	if not tenue then
		veille.prete = true
		return false
	end
	if veille.prete then
		veille.prete = false
		return true
	end
	return false
end

-- Anti-répétition des messages. `memoire` : table gardée par l'appelant.
function R.PeutDire(memoire, code, maintenant, intervalle)
	local dernier = memoire[code]
	if dernier and maintenant - dernier < intervalle then return false end
	memoire[code] = maintenant
	return true
end

local function pluriel(n, mot)
	return n .. " " .. mot .. (n > 1 and "s" or "")
end
R.Pluriel = pluriel

-- L'état en une ligne, pour /zant peche.
-- e : { module, raison, rang, canne, touches = { ... }, touchesArme = { ... } ou nil, mode,
--       canalisation, lancers, prises }
function R.Resume(e)
	local morceaux = { "module " .. tostring(e.module) .. (e.raison and (" (" .. e.raison .. ")") or "") }
	morceaux[#morceaux + 1] = e.rang and "sort connu" or "sort inconnu"
	morceaux[#morceaux + 1] = e.canne and "canne en main" or "pas de canne en main"
	if e.arme then morceaux[#morceaux + 1] = "arme retenue : " .. e.arme end
	if e.touches and #e.touches > 0 then
		morceaux[#morceaux + 1] = "touche " .. table.concat(e.touches, " ou ")
	else
		morceaux[#morceaux + 1] = "aucune touche liée"
	end
	if e.touchesArme then
		if #e.touchesArme > 0 then
			morceaux[#morceaux + 1] = "reprise de l'arme : touche " .. table.concat(e.touchesArme, " ou ")
		else
			morceaux[#morceaux + 1] = "aucune touche pour reprendre l'arme"
		end
	end
	if e.canalisation then
		morceaux[#morceaux + 1] = "ligne à l'eau"
	elseif e.mode then
		morceaux[#morceaux + 1] = "mode pêche en cours"
	end
	morceaux[#morceaux + 1] = "session : " .. pluriel(e.lancers or 0, "lancer") .. ", " .. pluriel(e.prises or 0, "prise")
	return "pêche : " .. table.concat(morceaux, " ; ") .. "."
end
