-- zant, Économie, calculs : logique pure. Aucun appel au jeu ici, tout est vérifiable
-- hors du jeu (outils/essais/essai-pages.lua).
--
-- Entrée : les sessions de la chronique (ZantCharDB.chronique.sessions), liste de
--   { debut = relevé, fin = relevé ou nil, recharge = true ou nil }, relevé = { t, cuivre, niveau, xp }
-- `fin.sur` : relevé de fin fiable (zant 0.5.3 et après). Sans cette marque, une fin à « 0 cuivre,
-- 0 XP » est une lecture fausse d'avant la 0.5.3 (le jeu rend zéro quand il se ferme) : son or et
-- son expérience sont inconnus, jamais affichés ni comptés.
-- `recharge` marque une session ouverte par un /reload : c'est la suite de la précédente.
-- Une session sans `fin` est soit celle en cours, soit une session coupée par un plantage.
local _, ns = ...

local C = {}
ns.EconomieCalculs = C

C.SEMAINE = 7 * 86400

local function nombre(valeur)
	if type(valeur) == "number" then return valeur end
	return nil
end

---------------------------------------------------------------------------
-- Textes
---------------------------------------------------------------------------

-- 21300 -> "21 300". Arrondi à l'entier.
function C.Nombre(valeur)
	valeur = nombre(valeur)
	if not valeur then return "?" end
	local chiffres = ("%d"):format(math.floor(math.abs(valeur) + 0.5))
	local groupes = chiffres:reverse():gsub("(%d%d%d)", "%1 "):reverse():gsub("^ ", "")
	return (valeur < 0 and chiffres ~= "0" and "-" or "") .. groupes
end

-- Une part (0.047) en pourcentage français à une décimale : "4,7".
function C.Pourcent(part)
	part = nombre(part)
	if not part then return "?" end
	return (("%.1f"):format(part * 100):gsub("%.", ","))
end

-- Une durée lisible : "42 s", "12 min", "3 h 05", "2 j 4 h". Négative : "0 s". Inconnue : "inconnue".
function C.Duree(secondes)
	secondes = nombre(secondes)
	if not secondes then return "inconnue" end
	secondes = math.floor(math.max(secondes, 0))
	if secondes < 60 then return secondes .. " s" end
	local minutes = math.floor(secondes / 60)
	if minutes < 60 then return minutes .. " min" end
	local heures = math.floor(minutes / 60)
	if heures < 24 then return ("%d h %02d"):format(heures, minutes % 60) end
	return ("%d j %d h"):format(math.floor(heures / 24), heures % 24)
end

-- Une somme en cuivre : "12 po 34 pa 56 pc". `avecSigne` : "+" devant un gain.
function C.Or(cuivre, avecSigne)
	cuivre = nombre(cuivre)
	if not cuivre then return "?" end
	local reste = math.floor(math.abs(cuivre) + 0.5)
	local signe = ""
	if reste > 0 then
		if cuivre < 0 then signe = "-" elseif avecSigne then signe = "+" end
	end
	local po, pa, pc = math.floor(reste / 10000), math.floor(reste / 100) % 100, reste % 100
	if po > 0 then return ("%s%s po %02d pa %02d pc"):format(signe, C.Nombre(po), pa, pc) end
	if pa > 0 then return ("%s%d pa %02d pc"):format(signe, pa, pc) end
	return ("%s%d pc"):format(signe, pc)
end

-- L'expérience gagnée. Quand un niveau a été pris, les points ne se comparent plus
-- (le relevé garde les points dans le niveau) : on annonce alors les niveaux.
function C.Experience(xp, niveaux)
	local morceaux = {}
	if nombre(niveaux) and niveaux > 0 then
		morceaux[#morceaux + 1] = "+" .. niveaux .. (niveaux > 1 and " niveaux" or " niveau")
	end
	if nombre(xp) and (xp ~= 0 or #morceaux == 0) then
		morceaux[#morceaux + 1] = (xp > 0 and "+" or "") .. C.Nombre(xp) .. " XP"
	end
	if #morceaux == 0 then return "—" end
	return table.concat(morceaux, ", ")
end

---------------------------------------------------------------------------
-- Calculs
---------------------------------------------------------------------------

-- Cuivre par heure, arrondi. nil si la durée est nulle, négative ou inconnue.
function C.OrParHeure(cuivre, secondes)
	cuivre, secondes = nombre(cuivre), nombre(secondes)
	if not cuivre or not secondes or secondes <= 0 then return nil end
	return math.floor(cuivre * 3600 / secondes + 0.5)
end

-- En dessous de cette durée, le rythme d'une seule session n'est pas affiché : extrapolé sur
-- quelques minutes, il trompe (constaté le 23/11/2026 : +36 pa en 11 min lu « +1 po 84 pa par heure »).
C.DUREE_MINI_RYTHME = 15 * 60

-- Le rythme d'un bilan de session s'il est assez long pour être parlant, sinon nil.
-- Les totaux, eux, gardent toujours leur rythme (C.Totaux).
function C.RythmeParlant(bilan)
	if not nombre(bilan.parHeure) or not nombre(bilan.duree) or bilan.duree < C.DUREE_MINI_RYTHME then return nil end
	return bilan.parHeure
end

-- Regroupe les sessions : une session marquée `recharge` est fondue dans la précédente.
-- `releveActuel` : relevé pris à l'instant, à donner seulement si la chronique enregistre
-- en ce moment ; il sert de fin provisoire à la dernière session si elle est ouverte.
-- Renvoie une liste chronologique de { debut, fin (ou nil), morceaux, enCours, interrompue }.
-- `interrompue` : le dernier morceau n'a pas de fin (plantage) ; `fin` est alors la
-- dernière fin connue du groupe, ou nil.
function C.Fusionner(sessions, releveActuel)
	local groupes = {}
	if type(sessions) ~= "table" then return groupes end
	local derniere = #sessions
	for i = 1, derniere do
		local session = sessions[i]
		if type(session) == "table" and type(session.debut) == "table" then
			local groupe = groupes[#groupes]
			if not (groupe and session.recharge) then
				groupe = { debut = session.debut, morceaux = 0, enCours = false, interrompue = false }
				groupes[#groupes + 1] = groupe
			end
			groupe.morceaux = groupe.morceaux + 1
			if type(session.fin) == "table" then
				groupe.fin, groupe.interrompue = session.fin, false
			elseif i == derniere and type(releveActuel) == "table" then
				groupe.fin, groupe.enCours, groupe.interrompue = releveActuel, true, false
			else
				groupe.interrompue = true
			end
		end
	end
	return groupes
end

-- Une fin fausse d'avant la 0.5.3 (même règle que ChroniqueJournal.FinDouteuse).
function C.FinDouteuse(debut, fin)
	if type(debut) ~= "table" or type(fin) ~= "table" or fin.sur then return false end
	return fin.cuivre == 0 and fin.xp == 0 and (debut.cuivre ~= 0 or debut.xp ~= 0)
end

-- Le bilan d'un groupe : { t (début), duree, cuivre, parHeure, xp, niveaux, enCours, interrompue, douteuse }.
-- Chaque champ chiffré est nil quand il ne peut pas être calculé.
-- `douteuse` : la fin enregistrée est fausse ; seule la durée est connue.
function C.Bilan(groupe)
	local debut, fin = groupe.debut, groupe.fin
	local bilan = { t = nombre(debut.t), enCours = groupe.enCours == true, interrompue = groupe.interrompue == true, douteuse = false }
	if type(fin) ~= "table" then return bilan end
	if bilan.t and nombre(fin.t) then bilan.duree = math.max(fin.t - bilan.t, 0) end
	if not bilan.enCours and C.FinDouteuse(debut, fin) then
		bilan.douteuse = true
		return bilan
	end
	if nombre(debut.cuivre) and nombre(fin.cuivre) then bilan.cuivre = fin.cuivre - debut.cuivre end
	if nombre(debut.niveau) and nombre(fin.niveau) then
		bilan.niveaux = fin.niveau - debut.niveau
		if bilan.niveaux == 0 and nombre(debut.xp) and nombre(fin.xp) then bilan.xp = fin.xp - debut.xp end
	end
	bilan.parHeure = C.OrParHeure(bilan.cuivre, bilan.duree)
	return bilan
end

-- Les bilans de toutes les sessions fusionnées, de la plus ancienne à la plus récente.
function C.Bilans(sessions, releveActuel)
	local bilans = {}
	for i, groupe in ipairs(C.Fusionner(sessions, releveActuel)) do bilans[i] = C.Bilan(groupe) end
	return bilans
end

-- Les `n` derniers bilans, du plus récent au plus ancien.
function C.Derniers(bilans, n)
	local liste = {}
	for i = #bilans, math.max(1, #bilans - n + 1), -1 do liste[#liste + 1] = bilans[i] end
	return liste
end

-- Totaux des bilans commencés à partir de `depuis` (nil : tous).
-- { sessions, duree, cuivre, parHeure, xp, niveaux }. Seuls les bilans dont la durée ET l'or
-- sont connus entrent dans `duree`, `cuivre` et `parHeure`, pour que le taux reste juste.
function C.Totaux(bilans, depuis)
	local total = { sessions = 0, duree = 0, cuivre = 0, xp = 0, niveaux = 0 }
	for _, bilan in ipairs(bilans) do
		if not depuis or (bilan.t and bilan.t >= depuis) then
			total.sessions = total.sessions + 1
			if bilan.duree and bilan.cuivre then
				total.duree = total.duree + bilan.duree
				total.cuivre = total.cuivre + bilan.cuivre
			end
			total.xp = total.xp + (bilan.xp or 0)
			total.niveaux = total.niveaux + math.max(bilan.niveaux or 0, 0)
		end
	end
	total.parHeure = C.OrParHeure(total.cuivre, total.duree)
	return total
end
