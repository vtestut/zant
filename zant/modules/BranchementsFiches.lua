-- zant, branchements : les fiches des addons logés dans la fenêtre, et les calculs purs
-- (échelle et position pour faire tenir une fenêtre dans une zone, strate, niveaux).
-- Aucun appel au jeu ici : ce fichier se teste en Lua simple.
-- Les chemins (`cadre`, `fonction`, `objet`) sont des textes, résolus en jeu par ns.Resoudre.
local _, ns = ...

local F = {}
ns.BranchementsFiches = F

-- Du meilleur au repli. « aucun » : même le bouton ne tient pas (addon absent...).
F.NIVEAUX = { "colle", "cote", "bouton" }
F.LIBELLES = {
	colle = "collée dans zant", cote = "à côté de zant", bouton = "bouton seulement", aucun = "rien ne tient",
}
F.COURTS = { colle = "collée", cote = "à côté", bouton = "bouton" }

-- En dessous de cette échelle, une fenêtre réduite n'est plus lisible : on passe « à côté ».
F.PLANCHER = 0.6
-- Au-dessus, une fenêtre agrandie devient floue et pataude : on s'arrête là, centrée.
F.PLAFOND = 1.5
-- Marge laissée tout autour d'une fenêtre collée, la même pour toutes (unités de la page).
F.MARGE = 8
-- Hauteur de la barre des pages (onglets, état, boutons) au-dessus de la zone.
F.HAUTEUR_BARRE = 48
-- Place du bouton « Ranger » au-dessus d'une fenêtre mise à côté (unités de la fenêtre zant).
F.HAUTEUR_RENVOI = 26
-- Marges de la zone de contenu dans la fenêtre zant. Copie de Fenetre.lua (montrerPage) :
-- sert seulement de secours quand la zone ne sait pas encore donner sa taille.
F.MARGES = { gauche = 16, haut = 34, droite = 14, bas = 14 }
-- Une fiche par fenêtre. Preuves (code installé le 22/11/2026, lecture seule) :
--   dj        : ForeverDungeonJournal/Core/Journal.lua:16947 (cadre), :18735 (bascule), Systems/Resize.lua:371 (échelle),
--               :388 (frame.resizeGrip) et :397-410 (un simple clic sur cette poignée ÉCRIT l'échelle du moment dans
--               ses réglages, :44-50 : celle que zant impose tant que la fenêtre est logée)
--   atlasloot : AtlasLootClassic/GUI/GUI.lua:1160 (bascule), :1521 (GUI.frame), :1190 (nom global trompeur), :245 (position notée à OnMouseUp)
--               AtlasLoot_BiS_GUI.lua:33-36 (bandeau de 24 sous le cadre), :1189-1197 (second bandeau, hauteur selon son texte)
--   attune    : Attune/Attune.lua:5773 (cadre, créé à la première ouverture), :10980 (bascule), :5517 (taille écrite dans ses réglages)
--   gearquest : GearQuestForever/Log.lua:17665 (cadre), :24624 (bascule), :277-283 (strate réimposée), :50 et :9453-9467 (rail d'onglets)
--   objectifs : ForeverGoalTracker/Core.lua:3754 (cadre), :13920 (bascule), :14212 (se replace à chaque OnShow)
--   companion : ForeverCompanion/Core.lua:5 (objet global), Bislist.lua:4 (570 x 640), :631-638 (cadre, créé à la première
--               ouverture, centré, strate HIGH, glisser sans rien noter), :1006-1014 (bascule), :1017-1045 (cadre détruit et
--               recréé sous le même nom), :714-715 et Compat.lua:590-612 (onglets de 54 posés à -2 du bord droit : 52 dépassent)
--   keeportoss : KeepOrToss/Window.lua:12 et :109-122 (cadre créé au chargement, 1000 x 620 plus 2 x 22 de bord, centré,
--               strate MEDIUM, glisser sans rien noter), Theme.lua:310 (bord de 22), Window.lua:2167 (bascule),
--               :1972-1980 (après une mise à jour, se referme à l'ouverture pour montrer ses nouveautés)
-- `largeur`, `hauteur` : mesures de la sonde ou du code, secours si le cadre ne donne pas sa taille.
-- `reconstruit` : méthodes de `objet` après lesquelles le cadre peut être un AUTRE objet sous le même nom
-- (l'ancien est abandonné par son addon) : le moteur les suit et reloge le nouveau.
-- `margeDroite`, `margeBas` : ce qui dépasse du cadre à droite et en bas (dans ses unités).
-- `scripts` : scripts en plus à surveiller. `sourisMuette` : le fond du cadre n'écoute plus la souris
-- tant qu'il est logé (ses boutons, si). Pour AtlasLoot : chaque clic relâché sur le fond écrit la position
-- du moment dans ses réglages (GUI.lua:245-248, :1202), donc la position collée.
--
-- Ajout du 23/11/2026 (testé en jeu, 0.5.2) : LFG Forever.
--   lfg        : LFGForever/core/window.lua:35 (nom du cadre), :57 (1165 x 620 au minimum, agrandissable), :89-106 (cadre
--                ordinaire, PAS un panneau du jeu : s'ouvre et se ferme en combat), :298-315 (onglets posés hors du bord
--                droit), :717 (leur largeur se lit sur frame.BetterTab), :591-594 et :1033-1034 (se remet à son échelle et à
--                sa place à chaque OnShow), :526-537 et :615-617 (un glisser par la barre de titre ÉCRIT la position dans
--                ses réglages), :573-580 et :699 (la poignée de taille aussi), :618 et :703 (frame.DragBar,
--                frame.ResizeButton), core/slash.lua:76 (bascule globale LFGForever_ToggleWindow).
--                L'outil de groupe du jeu (LFGParentFrame) n'a PAS de fiche : son addon est « Secure: 1 »
--                (Blizzard_GroupFinder_VanillaStyle.toc:5) et l'ouvrir depuis un addon salit LFGParentFrame.selectedTab, après
--                quoi la touche du joueur est refusée en combat (constaté par LFG Forever : core/window.lua:256-271,
--                core/blizzardtab.lua:10-31 et :59-62). Il reste accessible par sa touche et par les onglets de LFG Forever.
-- Aucune fenêtre DU JEU n'a de fiche (retirées après la 0.5.2) : la fiche de personnage et la carte du monde
-- sont des panneaux que le jeu place lui-même, et ouvrir la fiche de personnage depuis zant salissait son
-- exécution (« TextStatusBar.lua:110: attempt to compare a secret number value (execution tainted by 'zant') »).
-- `margeDroiteDe` : nom d'un enfant du cadre dont la largeur dépasse à droite (lue en jeu ; `margeDroite` sert de secours).
-- `enfantsMuets` : enfants du cadre qui n'écoutent plus la souris tant qu'il est logé (ils écriraient la position
-- ou la taille du moment dans les réglages de l'addon).
F.fiches = {
	{
		id = "lfg", titre = "LFG Forever", dossier = "LFGForever", niveau = "colle",
		cadre = "LFGForeverFrame", fonction = "LFGForever_ToggleWindow",
		largeur = 1165, hauteur = 620, margeDroite = 44, margeDroiteDe = "BetterTab",
		enfantsMuets = { "DragBar", "ResizeButton" },
	},
	{
		id = "dj", titre = "DungeonJournal", dossier = "ForeverDungeonJournal", niveau = "colle",
		cadre = "ForeverDungeonJournalFrame", fonction = "ForeverDungeonJournal_Toggle",
		largeur = 850, hauteur = 590,
		enfantsMuets = { "resizeGrip" },
	},
	{
		id = "atlasloot", titre = "AtlasLoot", dossier = "AtlasLootClassic", niveau = "colle",
		cadre = "AtlasLoot.GUI.frame", objet = "AtlasLoot.GUI", methode = "Toggle",
		largeur = 920, hauteur = 600, margeBas = 80, scripts = { "OnMouseUp" }, sourisMuette = true,
	},
	{
		id = "attune", titre = "Attune", dossier = "Attune", niveau = "colle",
		cadre = "Attune_MainFrame", fonction = "Attune_SlashCommandHandler", argument = "",
		largeur = 1010, hauteur = 597,
	},
	{
		id = "gearquest", titre = "GearQuest", dossier = "GearQuestForever", niveau = "colle",
		cadre = "GearQuestLogFrame", objet = "GearQuest.Log", methode = "Toggle",
		largeur = 768, hauteur = 512, margeDroite = 53,
	},
	{
		id = "objectifs", titre = "Forever Goal Tracker", dossier = "ForeverGoalTracker", niveau = "colle",
		cadre = "ForeverGoalTrackerFrame", fonction = "ForeverGoalTracker_Toggle",
		largeur = 1344, hauteur = 755,
	},
	{
		id = "companion", titre = "Forever Companion", dossier = "ForeverCompanion", niveau = "colle",
		cadre = "ForeverCompanionFrame", objet = "ForeverCompanion", methode = "ToggleBislist",
		largeur = 570, hauteur = 640, margeDroite = 52,
		reconstruit = { "ToggleBislist", "RefreshBislist", "OpenBislistForSpec" },
	},
	{
		id = "keeportoss", titre = "Keep or Toss", dossier = "KeepOrToss", niveau = "colle",
		cadre = "KeepOrTossFrame", fonction = "KeepOrToss_Toggle",
		largeur = 1044, hauteur = 664,
	},
}

F.parId = {}
for _, fiche in ipairs(F.fiches) do F.parId[fiche.id] = fiche end

-- Les pages : une par activité, pas par addon. `icone` (facultatif) : candidats pour ns.Page ;
-- sans lui, la fenêtre prend l'icône rangée sous l'id de la page (Fenetre.lua, S.ICONES).
-- `groupe` (facultatif) : groupe de la barre latérale ; sans lui il se déduit de `ordre` (Fenetre.lua, groupeDe).
-- La recherche de groupe va avec les autres addons.
F.pages = {
	{
		id = "groupe", titre = "Recherche de groupe", ordre = 780, groupe = "addons", fiches = { "lfg" },
		-- Blizzard_GroupFinder_VanillaStyle/Mainline/Blizzard_LFGVanilla_ParentFrame.xml:97
		icone = { "Interface\\Icons\\INV_SideTab_GroupFinder_c60" },
	},
	{ id = "donjons", titre = "Donjons et raids", ordre = 700, fiches = { "dj", "atlasloot", "attune" } },
	{ id = "equipement", titre = "Équipement", ordre = 720, fiches = { "gearquest", "companion" } },
	{ id = "quetes", titre = "Quêtes et objectifs", ordre = 740, fiches = { "objectifs" } },
	{
		id = "tri", titre = "Tri des objets", ordre = 760, fiches = { "keeportoss" },
		-- Blizzard_MainMenuBarBagButtons/Camelot/MainMenuBarBagButtons.xml:79
		icone = { "Interface\\Icons\\ui-hud-actionbar-bag" },
	},
}

function F.EstNiveau(niveau)
	return niveau == "colle" or niveau == "cote" or niveau == "bouton"
end

-- Le bouton « niveau » de la page tourne : collée, à côté, bouton, collée...
function F.NiveauSuivant(niveau)
	for i, nom in ipairs(F.NIVEAUX) do
		if nom == niveau then return F.NIVEAUX[i % #F.NIVEAUX + 1] end
	end
	return F.NIVEAUX[1]
end

-- Taille de la zone d'une page d'après les dimensions de la fenêtre (ns.FENETRE).
function F.ZoneTheorique(fenetre)
	local m = F.MARGES
	return fenetre.largeur - fenetre.barre - m.gauche - m.droite, fenetre.hauteur - m.haut - m.bas - F.HAUTEUR_BARRE
end

-- Loge un cadre dans une zone, de la même façon pour tous : la plus grande échelle qui tient
-- (proportions gardées, marge égale tout autour), centré. Tout est dans l'unité du parent du cadre.
--   cadre   : { largeur, hauteur (dans ses propres unités), echelle (la sienne, d'origine),
--               margeDroite, margeBas (ce qui dépasse du cadre, dans ses unités) }
--   zone    : { largeur, hauteur }
--   limites : { plancher, plafond, marge } ; par défaut F.PLANCHER, F.PLAFOND, F.MARGE
-- Renvoie { echelle, x, y, reduite, agrandie } : l'échelle à donner au cadre et le décalage de son
-- coin haut gauche par rapport à celui de la zone, dans les unités DU CADRE (c'est ce qu'attend
-- SetPoint ; y est négatif, vers le bas). L'échelle ne dépend pas de celle d'origine : c'est ce
-- qui rend les fenêtres uniformes. L'origine sert seulement à dire si on a réduit ou agrandi.
-- Renvoie nil et une raison si la fenêtre ne tient pas au-dessus du plancher de lisibilité.
function F.Placer(cadre, zone, limites)
	limites = limites or {}
	local plancher, plafond, marge = limites.plancher or F.PLANCHER, limites.plafond or F.PLAFOND, limites.marge or F.MARGE
	local largeur, hauteur = cadre.largeur, cadre.hauteur
	if not (largeur and hauteur and largeur > 0 and hauteur > 0) then return nil, "taille de la fenêtre inconnue" end
	if not (zone.largeur and zone.hauteur and zone.largeur > 2 * marge and zone.hauteur > 2 * marge) then
		return nil, "taille de la page inconnue"
	end
	local largeurTotale = largeur + (cadre.margeDroite or 0)
	local hauteurTotale = hauteur + (cadre.margeBas or 0)
	-- Arrondi vers le bas au millième : jamais un pixel de trop.
	local maximum = math.floor(math.min((zone.largeur - 2 * marge) / largeurTotale, (zone.hauteur - 2 * marge) / hauteurTotale) * 1000) / 1000
	if maximum < plancher then
		local texte = ("trop grande pour la page : il faudrait la réduire à %.2f, sous le minimum lisible de %.2f"):format(maximum, plancher)
		return nil, (texte:gsub("%.", ","))
	end
	local echelle = math.min(maximum, plafond)
	local origine = cadre.echelle or 1
	return {
		echelle = echelle,
		x = (zone.largeur - largeurTotale * echelle) / 2 / echelle,
		y = -(zone.hauteur - hauteurTotale * echelle) / 2 / echelle,
		reduite = echelle < origine, agrandie = echelle > origine,
	}
end

-- Une longueur mesurée à l'échelle effective `de`, exprimée à l'échelle effective `vers`.
-- Échelle inconnue ou nulle : la longueur telle quelle.
function F.Convertir(longueur, de, vers)
	if not (de and vers and de > 0 and vers > 0) then return longueur end
	return longueur * de / vers
end
local STRATES = { "BACKGROUND", "LOW", "MEDIUM", "HIGH", "DIALOG", "FULLSCREEN", "FULLSCREEN_DIALOG", "TOOLTIP" }
local RANG = {}
for rang, strate in ipairs(STRATES) do RANG[strate] = rang end

-- La strate à imposer à un cadre pour qu'il passe au-dessus de son hôte ; nil s'il y est déjà
-- (ou si une des deux strates est inconnue : dans le doute on ne touche à rien).
function F.StrateAuDessus(strate, strateHote)
	local rang, rangHote = RANG[strate], RANG[strateHote]
	if not rang or not rangHote or rang > rangHote then return nil end
	return STRATES[math.min(rangHote + 1, #STRATES)]
end
