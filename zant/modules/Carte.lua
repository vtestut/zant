-- zant, carte et minimap : qui dessine quoi sur la carte du monde et sur la minimap.
-- Données pures et fonctions pures (aucun appel au jeu ni à un autre addon) : essayées hors jeu
-- par outils/essais/essai-carte.lua. Tout ce qui touche un autre addon ou un réglage du jeu est
-- dans CarteActions.lua. Même principe que Sources.lua (page « Infobulles et sacs »), dont ce
-- fichier reprend Suivre, Disposer et Borner.
-- Chaque entrée a été lue le 22/11/2026 dans le code installé : `preuve` donne fichier:ligne.
local _, ns = ...

local S = ns.Sources
local C = {}
ns.Carte = C

C.ONGLETS = { "carte", "minimap" }

-- Groupes : ce qu'on VOIT. Deux addons dans le même groupe montrent la même chose (doublon),
-- sauf si le groupe est marqué `distinctes` (choses voisines, rangées ensemble pour la lecture).
-- famille : la section repliable de la page ; icone : une clé de C.ICONES (l'icône que le joueur
-- voit sur sa carte pour cette chose) ; court : le nom de la rangée quand `nom` est trop long.
C.GROUPES = {
	tout = { nom = "Interrupteurs généraux", distinctes = true, famille = "general", icone = "questie" },
	disponibles = { nom = "Quêtes disponibles", famille = "quetes", icone = "disponible" },
	sortes = { nom = "Quêtes disponibles, par sorte", distinctes = true, famille = "quetes", icone = "disponible" },
	rendre = { nom = "Quêtes à rendre", famille = "quetes", icone = "rendre" },
	objectifs = { nom = "Objectifs de quête", famille = "quetes", icone = "objectif" },
	ou = { nom = "Où les icônes de quête apparaissent", distinctes = true, famille = "quetes", icone = "carte" },
	patrouilles = { nom = "Trajets de patrouille des PNJ", court = "Patrouilles des PNJ", famille = "quetes", icone = "trajet" },
	vol = { nom = "Maîtres de vol", famille = "voyage", icone = "vol" },
	reparateurs = { nom = "Réparateurs", famille = "pnj", icone = "reparateur" },
	vendeurs = { nom = "Tous les marchands", famille = "marchands", icone = "vendeur" },
	marchands = { nom = "Marchands, par sorte", distinctes = true, famille = "marchands", icone = "vendeur" },
	aubergistes = { nom = "Aubergistes", famille = "pnj", icone = "aubergiste" },
	banquiers = { nom = "Banquiers", famille = "pnj", icone = "banquier" },
	courrier = { nom = "Boîtes aux lettres", famille = "pnj", icone = "courrier" },
	encheres = { nom = "Hôtel des ventes", famille = "pnj", icone = "encheres" },
	classe = { nom = "Maîtres de classe", famille = "pnj", icone = "classe" },
	metier = { nom = "Maîtres de métier", famille = "pnj", icone = "metier" },
	armes = { nom = "Maîtres d'armes", famille = "pnj", icone = "armes" },
	ecuries = { nom = "Maîtres des écuries", famille = "pnj", icone = "ecurie" },
	esprits = { nom = "Esprits guérisseurs", famille = "pnj", icone = "esprit" },
	pierres = { nom = "Pierres de rencontre", famille = "donjons", icone = "pierre" },
	rares = { nom = "Monstres rares", famille = "pnj", icone = "rare" },
	donjons = { nom = "Entrées de donjon et de raid", court = "Entrées de donjon et raid", famille = "donjons", icone = "donjon" },
	carteDonjon = { nom = "Carte du donjon quand je suis dedans", court = "Carte du donjon", famille = "donjons", icone = "crane" },
	transports = { nom = "Bateaux et zeppelins", distinctes = true, famille = "voyage", icone = "bateau" },
	recolte = { nom = "Minerais et herbes", famille = "recolte", icone = "minerai" },
	tresors = { nom = "Coffres et bancs de poissons", distinctes = true, famille = "recolte", icone = "coffre" },
	livres = { nom = "Livres de la bibliothèque", court = "Livres", famille = "divers", icone = "livre" },
	equipement = { nom = "Équipement à obtenir", famille = "divers", icone = "equipement" },
	joueurs = { nom = "Moi et les autres joueurs", distinctes = true, famille = "divers", icone = "fleche" },
	coordonnees = { nom = "Coordonnées", famille = "divers", icone = "longuevue" },
	zones = { nom = "Sous le nom des zones", distinctes = true, famille = "divers", icone = "carte" },
	explorer = { nom = "Exploration", distinctes = true, famille = "divers", icone = "point" },
	jeu = { nom = "Réglages du jeu", distinctes = true, famille = "divers", icone = "carte" },
}

-- Le module « carte » de zant ne tient que les trois lignes du jeu (niveau J) ; son titre, tel
-- qu'il est écrit dans la page Réglages et rappelé sur ces lignes.
C.TITRE_MODULE = "Trois réglages du jeu sur la carte"

-- Les familles de la page, dans l'ordre : chacune se replie d'un clic sur son titre.
C.FAMILLES = {
	{ id = "quetes", nom = "Quêtes" },
	{ id = "pnj", nom = "PNJ et services" },
	{ id = "marchands", nom = "Marchands" },
	{ id = "voyage", nom = "Voyage" },
	{ id = "recolte", nom = "Récolte" },
	{ id = "donjons", nom = "Donjons" },
	{ id = "divers", nom = "Divers" },
	{ id = "general", nom = "Réglages généraux" },
	{ id = "tailles", nom = "Tailles et distances" },
}

-- Les colonnes de la grille : un petit interrupteur par addon. « autre » : le jeu lui-même ou un
-- addon qui n'a qu'une ligne ou deux (Books on Map, GearQuest, Dungeon Journal).
C.COLONNES = { "Questie", "OpenMap", "ForeverCompanion", "autre" }
C.NOMS_COLONNES = { Questie = "Questie", OpenMap = "OpenMap", ForeverCompanion = "Companion", autre = "Autre" }

-- Les icônes : pour chaque chose, les images à essayer dans l'ordre. { atlas = } : un atlas du
-- jeu, pris seulement s'il existe (C_Texture.GetAtlasInfo) ; { texture = } : un fichier, pris si
-- le jeu l'accepte (SetTexture renvoie false sinon) ; `addon` : le fichier appartient à cet addon,
-- on ne l'essaie que s'il est chargé. La dernière de chaque liste est une image du jeu.
-- Preuves (lues le 22/11/2026) : Q = Questie/Questie.lua:237-268 ; QM = Questie/Modules/QuestieMenu/
-- QuestieMenu.lua:43-65 ; OT = OpenMap/Map/Townsfolk.lua:13-38 ; OQ = OpenMap/Map/Quests.lua:26-30 ;
-- OD = OpenMap/Map/Dungeons.lua:33-34,2090 ; OS = OpenMap/Map/Stitch.lua:1163-1166,1366 ;
-- FC = ForeverCompanion/GatherMap.lua:18-19,130,324.
local QUESTIE_ICONES = "Interface\\AddOns\\Questie\\Icons\\"
local function deQuestie(fichier) return { texture = QUESTIE_ICONES .. fichier, addon = "Questie" } end
local QUETE_DU_JEU = { texture = "Interface\\GossipFrame\\AvailableQuestIcon" } -- Blizzard_UIPanels_Game/Mainline/QuestFrameTemplates.xml:136 ; OQ:30
local FORMATEUR = { texture = "Interface\\GossipFrame\\TrainerGossipIcon" }     -- OT:30
local MARCHAND = { texture = "Interface\\GossipFrame\\VendorGossipIcon" }       -- OT:15
local CRANE = { texture = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull" } -- Blizzard_NamePlates/Blizzard_NamePlates.xml:279 ; OD:2090
local CARTE = { texture = "Interface\\Icons\\INV_Misc_Map02" }                  -- Blizzard_AdventureMap/Blizzard_AdventureMap.lua:11
local FLECHE = { texture = "Interface\\Minimap\\MinimapArrow" }                 -- OS:1366 ; Blizzard_GlueXML/Mainline/Redlist.xml:61
C.ICONE_INCONNUE = "Interface\\Icons\\INV_Misc_QuestionMark"                   -- Blizzard_AddOnList/AddonList.lua:394
C.ICONES = {
	questie = { deQuestie("questie.png"), QUETE_DU_JEU },                       -- Questie/Questie_Forever.toc:31
	disponible = { deQuestie("available.blp"), QUETE_DU_JEU },                  -- Q:243
	repetable = { deQuestie("repeatable.blp"), QUETE_DU_JEU },                  -- Q:250
	fete = { deQuestie("eventquest.blp"), QUETE_DU_JEU },                       -- Q:252
	jcj = { deQuestie("pvpquest.blp"), QUETE_DU_JEU },                          -- Q:254
	butin = { deQuestie("loot.blp"), QUETE_DU_JEU },                            -- Q:239
	rendre = { deQuestie("complete.blp"), { texture = "Interface\\GossipFrame\\ActiveQuestIcon" } }, -- Q:245 ; OQ:28
	objectif = { deQuestie("slay.blp"), { texture = "Interface\\GossipFrame\\IncompleteQuestIcon" } }, -- Q:238 ; OQ:27
	trajet = { deQuestie("route.tga"), FLECHE },                                -- Q:265
	vol = { { texture = "Interface\\Minimap\\Tracking\\FlightMaster" }, { texture = "Interface\\TaxiFrame\\UI-Taxi-Icon-Green" } }, -- QM:44 ; OpenMap/Map/Flights.lua:22
	reparateur = { { texture = "Interface\\Minimap\\Tracking\\Repair" }, MARCHAND },      -- OT:17
	vendeur = { MARCHAND },                                                               -- OT:15
	-- Marchands par sorte : les images que Questie pose lui-même sur la carte (QM:52-58,64-65). Un
	-- nombre est un numéro de fichier du jeu, donné tel quel à SetTexture, comme le fait Questie.
	nourriture = { { texture = 133964 }, MARCHAND },                                      -- QM:57 (pain)
	boisson = { { texture = 134712 }, MARCHAND },                                         -- QM:56 (eau)
	munitions = { { texture = "Interface\\Minimap\\Tracking\\Ammunition" }, MARCHAND },   -- QM:52
	composants = { { texture = "Interface\\Minimap\\Tracking\\Reagents" }, MARCHAND },    -- QM:64
	poisons = { { texture = "Interface\\Minimap\\Tracking\\Poisons" }, MARCHAND },        -- QM:65
	sacs = { { texture = 133634 }, MARCHAND },                                            -- QM:53 (petite bourse)
	potions = { { texture = 134831 }, MARCHAND },                                         -- QM:54 (potion de soins)
	fournitures = { { texture = 132912 }, MARCHAND },                                     -- QM:55 (fil)
	familier = { { texture = 132165 }, MARCHAND },                                        -- QM:58 (nourrir le familier)
	aubergiste = { { texture = "Interface\\Minimap\\Tracking\\Innkeeper" }, { texture = "Interface\\GossipFrame\\BinderGossipIcon" } }, -- OT:19
	banquier = { { texture = "Interface\\Minimap\\Tracking\\Banker" }, { texture = "Interface\\GossipFrame\\BankerGossipIcon" } },     -- OT:21
	courrier = { { texture = "Interface\\Minimap\\Tracking\\Mailbox" }, { texture = "Interface\\Icons\\INV_Letter_15" } },             -- OT:24 ; QM:50
	encheres = { { texture = "Interface\\Minimap\\Tracking\\Auctioneer" }, MARCHAND },    -- OT:26
	classe = { { texture = "Interface\\Minimap\\Tracking\\Class" }, FORMATEUR },          -- OT:30 ; QM:46
	metier = { { texture = "Interface\\Minimap\\Tracking\\Profession" }, FORMATEUR },     -- OT:32 ; QM:51
	armes = { deQuestie("weaponmaster.blp"), FORMATEUR },                                 -- QM:49
	ecurie = { { texture = "Interface\\Minimap\\Tracking\\StableMaster" }, { texture = "Interface\\GossipFrame\\PetitionGossipIcon" } }, -- OT:28 ; QM:47
	esprit = { { atlas = "poi-soulspiritghost" }, { texture = "Interface\\RaidFrame\\Raid-Icon-Rez" } }, -- OT:36 ; QM:48
	rare = { { atlas = "VignetteKillElite" }, { texture = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" } }, -- OT:38
	pierre = { deQuestie("mstone.blp"), { atlas = "dungeon" }, CRANE },                   -- QM:45
	donjon = { { atlas = "dungeon" }, CRANE },                                            -- OD:33
	raid = { { atlas = "raid" }, CRANE },                                                 -- OD:34
	crane = { { atlas = "DungeonSkull" }, CRANE },                                        -- OD:2090
	bateau = { { atlas = "Ships_CargoShip-Map" }, FLECHE },                               -- OS:1163
	zeppelin = { { atlas = "vehicle-air-horde" }, { texture = "Interface\\Vehicles\\SeatIndicator\\Vehicle-HordeZeppelin" } }, -- OS:1166
	route = { { atlas = "Waypoint-MapPin-Untracked" }, FLECHE },                          -- OpenMap/Map/Nav.lua:374
	minerai = { { texture = "Interface\\Icons\\INV_Ore_Copper_01" } },                    -- FC:130
	herbe = { { texture = "Interface\\Icons\\INV_Misc_Flower_02" } },                     -- FC:130,324
	coffre = { { atlas = "VignetteLoot" }, { texture = "Interface\\Icons\\INV_Box_01" } }, -- FC:18
	poisson = { { texture = "Interface\\Icons\\Trade_Fishing" } },                        -- FC:19
	livre = { { texture = "Interface\\Icons\\INV_Misc_Book_09" } },                       -- Books_on_map_Forever/Core/Core.lua:6
	equipement = { { texture = "Interface\\AddOns\\GearQuestForever\\Art\\GearQuest-Icon", addon = "GearQuestForever" }, -- GearQuestForever.toc:7
		{ texture = "Interface\\Icons\\INV_Box_01" } },
	fleche = { FLECHE },
	point = { { atlas = "WhiteCircle-RaidBlips" }, FLECHE },                              -- OpenMap/Map/Nav.lua:467 ; Explore.lua:25
	amis = { { atlas = "socialqueuing-icon-group" }, { texture = "Interface\\FriendsFrame\\UI-Toast-FriendOnlineIcon" } }, -- OpenMap/Map/Friends.lua:43
	longuevue = { { texture = "Interface\\Icons\\INV_Misc_Spyglass_03" } },               -- OpenMap/Map/Panel.lua:1519
	loupe = { { texture = "Interface\\Icons\\INV_Misc_Spyglass_01" } },                   -- OpenMap/Map/Panel.lua:1525
	carte = { CARTE },
}
C.ORDRE_GROUPES = { "tout", "disponibles", "sortes", "rendre", "objectifs", "ou", "patrouilles",
	"vol", "reparateurs", "aubergistes", "banquiers", "courrier", "encheres", "classe", "metier", "armes",
	"ecuries", "esprits", "vendeurs", "marchands", "pierres", "rares", "donjons", "carteDonjon", "transports", "recolte", "tresors", "livres",
	"equipement", "joueurs", "coordonnees", "zones", "explorer", "jeu" }

-- Une entrée (les champs de Sources.lua, plus ceux marqués +) :
--   id, addon, nom, clair, exemple, attention, groupe, partiel, nuance, preuve : comme Sources.lua
--   lieu     : "carte" (carte du monde), "minimap", ou "deux" (+ un seul réglage pour les deux)
--   niveau   : "A" fonction publique de l'addon qui inverse le réglage ; "B" écriture du réglage
--              puis appel de ce que la propre case de l'addon appelle ; "C" aucun moyen sûr ;
--              "J" (+) réglage du jeu (CVar), tenu par le noyau (ns.TenirCVar)
--   chemin, affiche, masque, absent : comme Sources.lua
--   ecritNil : (+) l'état pour lequel l'addon écrit « rien » (nil) au lieu d'une valeur
--   sansNil  : (+) ne jamais remettre « rien » en annulant : l'addon ne redessine que les clés présentes
--   cvar     : (+) niveau J, le nom du réglage du jeu
--   bascule  : niveau A, l'appel qui inverse le réglage
--   apres    : (+) liste d'appels à faire après un changement, pour redessiner tout de suite
--   ouvrir   : l'appel qui ouvre les options de l'addon ; ou : où y trouver le réglage
--   maitres  : (+) { tous = {ids}, carte = {ids}, minimap = {ids} } : les interrupteurs généraux
--              qui, cachés, cachent aussi cette ligne
--   mots     : (+) { affiche = , masque = } quand « Affiché / Caché » ne convient pas
--   reload   : (+) le changement ne prend effet qu'après /reload
--   existe   : (+) un chemin que l'addon doit avoir rempli (une table) pour que la ligne ait un
--              sens pour ce personnage ; sinon elle n'est pas montrée (état "sans_objet")
-- Un appel : { objet = chemin depuis les globales | questie = nom d'un module de Questie
--   (QuestieLoader:ImportModule), methode = , soi = l'objet est passé en premier, arg = "affiche"
--   (vrai si la ligne devient affichée) ou "vrai", argument = une valeur fixe à passer,
--   quand = seulement si la ligne devient cela,
--   requis = sans lui la ligne n'est pas réglable d'ici } ou { slash = nom dans SlashCmdList, texte = }.
-- Un appel `ouvrir` qui BASCULE (un second appel refermerait la fenêtre d'options) dit en plus
--   comment savoir qu'elle est déjà à l'écran : cadre = son nom global, ou ouverte = un appel qui
--   rend vrai. Déjà ouverte : zant n'appelle rien.

-- Questie : ce que ses propres cases appellent (Modules/Options/NativeOptions/NativeOptionsIcons.lua).
local NOTES = { questie = "QuestieQuest", methode = "ToggleNotes", soi = true, arg = "affiche", requis = true }
local DISPONIBLES = { questie = "QuestieQuest", methode = "ToggleAvailableQuests", arg = "affiche", requis = true }
local REMISE = { questie = "QuestieQuest", methode = "SmoothReset", soi = true, requis = true }
local TRAJETS = { questie = "QuestieWaypoints", methode = "Refresh", requis = true }
-- PNJ de service : la case de Questie appelle une fonction locale (QuestieMenu.lua:147, 237). La
-- seule voie publique est celle que Questie prend lui-même pour tout redessiner : OnLogin(true),
-- qui retire puis repose chaque sorte (QuestieMenu.lua:277-307 ; QuestieQuest.lua:408).
local PNJ_QUESTIE = { questie = "QuestieMenu", methode = "OnLogin", soi = true, arg = "vrai", requis = true }
-- La case « Objectifs » de Questie fait deux appels de plus que ToggleNotes (NativeOptionsIcons.lua:
-- 245-250 ; Network/QuestiePartyObjectives.lua:670 ; NativeOptionsIcons.lua:1122). Sans `requis` :
-- s'ils manquent, les icônes sont quand même redessinées.
local OBJECTIFS_DU_GROUPE = { questie = "QuestiePartyObjectives", methode = "ScheduleUpdate", soi = true }
local THEME_QUESTIE = { questie = "QuestieOptionsUtils", methode = "DetermineTheme" }
-- « /questie » seul BASCULE sa fenêtre d'options (Modules/QuestieSlash.lua:36, 55-58 ;
-- Options/QuestieOptionsEngine.lua:611-616) : `ouverte` dit si elle est déjà à l'écran.
local OPTIONS_QUESTIE = { slash = "ACECONSOLE_QUESTIE", texte = "",
	ouverte = { questie = "QuestieOptionsEngine", methode = "IsShown", soi = true } }
local MAITRES_QUESTIE = { tous = { "q_tout" }, carte = { "q_carte" }, minimap = { "q_minimap" } }
local RELU_QUESTIE = " ; relu par Modules/FramePool/QuestieFrame.lua:501-521"

-- OpenMap : l'intérieur de l'addon (son API publique ne règle rien : OpenMap/API.lua:4-5).
-- Son menu fait exactement ceci : db[clé] = valeur puis mod:Refresh() (Map/Panel.lua:206).
local MODULE_OPENMAP = { "OpenMap", "modules", "worldmap" } -- Core.lua:11, 129-142
local OPENMAP = { objet = MODULE_OPENMAP, methode = "Refresh", soi = true, requis = true }
local PNJ_OPENMAP = { objet = MODULE_OPENMAP, methode = "RefreshTownsfolk", soi = true, requis = true }
local OPTIONS_OPENMAP = { slash = "OPENMAP", texte = "" } -- Init.lua:36-41, 73, 107
local OU_OPENMAP = "le menu en haut de sa carte"

local FC_RECOLTE = { objet = { "ForeverCompanion" }, methode = "RefreshGatherMap", soi = true, requis = true }
-- Sans page, OpenOptions referme la fenêtre déjà ouverte ; avec une page, elle ouvre toujours
-- (Options.lua:1012-1021).
local OPTIONS_FC = { objet = { "ForeverCompanion" }, methode = "OpenOptions", soi = true, argument = "general" }
local MAITRES_FC = { tous = { "fc_recolte" } }
-- « /bom » seul BASCULE sa fenêtre d'options (Core/Commands.lua:43, 83-84 ; modules/Options.lua:299, 526).
local OPTIONS_LIVRES = { slash = "BOOKSONMAP", texte = "", cadre = "BooksOnMapForeverOptions" }
local ACTIVE = { affiche = "Activé", masque = "Désactivé" }

local function questie(cle) return { "Questie", "db", "profile", cle } end
local function compagnon(cle) return { "ForeverCompanion", "db", "global", cle } end

-- Une ligne de Questie réglée par une case de ses options.
local function ligneQuestie(id, lieu, groupe, cle, apres, clair, exemple, preuve, plus)
	local source = { id = id, addon = "Questie", nom = "Questie", lieu = lieu, groupe = groupe, clair = clair, exemple = exemple,
		niveau = "B", chemin = questie(cle), affiche = true, masque = false, apres = { apres }, ouvrir = OPTIONS_QUESTIE,
		maitres = MAITRES_QUESTIE, preuve = "Questie/Modules/Options/NativeOptions/" .. preuve }
	for cle2, valeur in pairs(plus or {}) do source[cle2] = valeur end
	return source
end

-- Une sorte de PNJ de service de Questie : un seul réglage pour la carte et la minimap.
-- `ligneDeLaCle` (facultatif) : la ligne de QuestieMenu.lua où la clé est écrite, pour une sorte
-- absente des réglages par défaut de Questie (QuestieOptionsDefaults.lua:204-221).
local function pnjQuestie(id, groupe, cle, clair, exemple, ligneDeLaCle)
	return { id = id, addon = "Questie", nom = "Questie", lieu = "deux", groupe = groupe, clair = clair, exemple = exemple,
		niveau = "B", chemin = { "Questie", "db", "profile", "townsfolkConfig", cle }, affiche = true, masque = false,
		absent = "masque", sansNil = true, apres = { PNJ_QUESTIE }, ouvrir = OPTIONS_QUESTIE, ou = "son bouton de minimap",
		maitres = MAITRES_QUESTIE,
		preuve = "Questie/Modules/QuestieMenu/QuestieMenu.lua:" .. (ligneDeLaCle and (ligneDeLaCle .. ",") or "")
			.. "143-145,237,277-307 ; Options/QuestieOptionsDefaults.lua:204-221 ; Quest/QuestieQuest.lua:206-216" }
end

-- Une sorte de marchands de Questie (lu le 23/11/2026). Même réglage et même redessin que ses
-- autres PNJ : la case de son sous-menu « Vendeur » inverse townsfolkConfig[sorte] puis appelle la
-- fonction locale toggle (QuestieMenu.lua:231-242, 374-388, 441), et OnLogin(true) refait de même
-- pour chaque clé présente (277-296). Le réglage est dans le profil de Questie (« Default »,
-- commun à tous les personnages : Questie.lua:35) ; la liste des marchands, elle, est refaite à
-- chaque connexion pour le personnage (Townsfolk.lua:299-330, 353-381 ; QuestieInit.lua:212,333) :
-- sans cette liste, Questie ne propose pas la sorte (QuestieMenu.lua:378) et nous non plus.
-- Sortes présentes sur Forever, qui a le contenu d'origine (Expansions.lua:12,21) : composants,
-- poisons, fournitures, sacs, potions, nourriture, boissons, munitions, et nourriture de familier
-- pour les chasseurs.
local function marchandQuestie(id, cle, icone, court, clair, exemple, nuance, preuve)
	local source = pnjQuestie(id, "marchands", cle, clair, exemple)
	source.icone, source.court, source.nuance = icone, court, nuance
	source.existe = { "Questie", "db", "char", "vendorList", cle }
	source.ou = "son bouton de minimap, sous-menu « Vendeur »"
	source.preuve = "Questie/Modules/QuestieMenu/QuestieMenu.lua:143-145,157-160,231-242,277-296,374-388 ; Townsfolk.lua:" .. preuve
		.. " ; Options/QuestieOptionsDefaults.lua:204-221 ; Questie.lua:35"
	return source
end
local A_MON_NIVEAU = "seulement ceux qui en vendent pour ton niveau (jusqu'à 20 niveaux en dessous)"

-- Une ligne d'OpenMap : une clé de son réglage, puis son propre redessin.
local function ligneOpenMap(id, groupe, cle, clair, exemple, preuve, plus)
	local source = { id = id, addon = "OpenMap", nom = "OpenMap", lieu = "carte", groupe = groupe, clair = clair, exemple = exemple,
		niveau = "B", chemin = { "OpenMap", "modules", "worldmap", "db", cle }, affiche = true, masque = false,
		apres = { OPENMAP }, ouvrir = OPTIONS_OPENMAP, ou = OU_OPENMAP,
		preuve = "OpenMap/Map/Panel.lua:206," .. preuve .. " ; WorldMap.lua:2007-2035 ; Core.lua:163-165" }
	for cle2, valeur in pairs(plus or {}) do source[cle2] = valeur end
	return source
end

-- Une sorte de PNJ d'OpenMap (il lit la base de PNJ de Questie : Map/Townsfolk.lua:1-5).
local function pnjOpenMap(id, groupe, cle, clair, exemple)
	return { id = id, addon = "OpenMap", nom = "OpenMap", lieu = "carte", groupe = groupe, clair = clair, exemple = exemple,
		niveau = "B", chemin = { "OpenMap", "modules", "worldmap", "db", "townsfolk", cle }, affiche = true, masque = false,
		apres = { PNJ_OPENMAP }, ouvrir = OPTIONS_OPENMAP, ou = OU_OPENMAP,
		preuve = "OpenMap/Map/Panel.lua:273-276 ; Townsfolk.lua:13-44,257-265" }
end

C.liste = {
	-- Interrupteurs généraux ---------------------------------------------------
	ligneQuestie("q_tout", "deux", "tout", "enabled", NOTES, "Toutes les icônes de Questie",
		"toutes ses icônes de quête et de PNJ, sur la carte et sur la minimap", "NativeOptionsIcons.lua:69-70" .. RELU_QUESTIE,
		{ maitres = false }),
	ligneQuestie("q_carte", "carte", "tout", "enableMapIcons", NOTES, "Icônes de Questie sur la carte du monde",
		"ses icônes de quête et de PNJ sur la grande carte", "NativeOptionsIcons.lua:407-408 ; OpenMap fait de même : OpenMap/Map/Panel.lua:233-245",
		{ maitres = { tous = { "q_tout" } } }),
	ligneQuestie("q_minimap", "minimap", "tout", "enableMiniMapIcons", NOTES, "Icônes de Questie sur la minimap",
		"ses icônes de quête et de PNJ autour de toi, sur la minimap", "NativeOptionsIcons.lua:482-483" .. RELU_QUESTIE,
		{ maitres = { tous = { "q_tout" } } }),
	{ id = "fc_recolte", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "deux", groupe = "tout",
		clair = "Tous les points de récolte", exemple = "ses minerais, herbes, coffres et bancs de poissons, carte et minimap",
		attention = "cacher arrête aussi l'enregistrement des points que tu récoltes",
		niveau = "B", chemin = compagnon("gather_enabled"), affiche = true, masque = false, absent = "affiche",
		apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC,
		preuve = "ForeverCompanion/Options.lua:554-556 ; GatherMap.lua:28,613 ; Config.lua:17" },

	-- Quêtes ---------------------------------------------------------------------
	ligneQuestie("q_disponibles", "deux", "disponibles", "enableAvailable", DISPONIBLES, "Quêtes que je peux prendre",
		"un point d'exclamation jaune sur le PNJ qui donne la quête", "NativeOptionsIcons.lua:142-143" .. RELU_QUESTIE),
	ligneQuestie("q_repetables", "deux", "sortes", "showRepeatableQuests", DISPONIBLES, "Quêtes répétables",
		"un point d'exclamation bleu", "NativeOptionsIcons.lua:181-182"),
	ligneQuestie("q_evenement", "deux", "sortes", "showEventQuests", DISPONIBLES, "Quêtes des fêtes saisonnières",
		"les quêtes qui n'existent que pendant une fête du jeu", "NativeOptionsIcons.lua:168-169"),
	ligneQuestie("q_donjon", "deux", "sortes", "showDungeonQuests", DISPONIBLES, "Quêtes de donjon",
		"les quêtes à faire dans un donjon", "NativeOptionsIcons.lua:207-208"),
	ligneQuestie("q_raid", "deux", "sortes", "showRaidQuests", DISPONIBLES, "Quêtes de raid",
		"les quêtes à faire dans un raid", "NativeOptionsIcons.lua:220-221"),
	ligneQuestie("q_jcj", "deux", "sortes", "showPvPQuests", DISPONIBLES, "Quêtes de joueur contre joueur",
		"les quêtes des champs de bataille", "NativeOptionsIcons.lua:194-195"),
	ligneQuestie("q_objets", "deux", "sortes", "enableAvailableItems", DISPONIBLES, "Quêtes lancées par un objet",
		"l'endroit où trouver un objet qui lance une quête", "NativeOptionsIcons.lua:155-156"),
	ligneQuestie("q_rendre", "deux", "rendre", "enableTurnins", DISPONIBLES, "Quêtes terminées, à rendre",
		"un point d'interrogation jaune sur le PNJ à qui rendre la quête", "NativeOptionsIcons.lua:233-234" .. RELU_QUESTIE),
	ligneQuestie("q_objectifs", "deux", "objectifs", "enableObjectives", NOTES, "Objectifs de mes quêtes",
		"une icône sur chaque monstre à tuer ou objet à ramasser", "NativeOptionsIcons.lua:245-250" .. RELU_QUESTIE,
		{ apres = { NOTES, OBJECTIFS_DU_GROUPE, THEME_QUESTIE } }),
	{ id = "jeu_objectifs", nom = "Le jeu", lieu = "carte", groupe = "objectifs",
		clair = "Objectifs de quête du jeu", exemple = "des zones bleues et des numéros là où faire la quête",
		partiel = true, nuance = "le jeu montre une zone à fouiller, Questie une icône par monstre ou objet",
		niveau = "J", cvar = "questPOI", affiche = "1", masque = "0",
		preuve = "Blizzard_SharedMapDataProviders/QuestDataProvider.lua:109,122 ; Blizzard_WorldMap/Blizzard_WorldMapTemplates.lua:360" },
	ligneOpenMap("om_quetes", "objectifs", "allQuests", "Quêtes de mon journal, toutes zones",
		"les quêtes de mon journal sur toute la carte, pas seulement dans la zone regardée", "230-231 ; Quests.lua:24,296",
		{ partiel = true, nuance = "étend l'affichage du jeu à toutes les zones ; ne remplace pas les icônes de Questie" }),
	ligneQuestie("q_inexplore", "carte", "ou", "hideUnexploredMapIcons", NOTES, "Icônes de quête dans les zones pas encore explorées",
		"les icônes de Questie là où la carte est encore cachée", "NativeOptionsIcons.lua:448-449 (réglage inversé : la clé dit « cacher »)",
		{ affiche = false, masque = true }),
	ligneQuestie("q_continent", "carte", "ou", "hideIconsOnContinents", REMISE, "Icônes de quête sur la carte d'un continent",
		"les icônes de Questie quand on regarde un continent entier", "NativeOptionsIcons.lua:461-462 (réglage inversé : la clé dit « cacher »)",
		{ affiche = false, masque = true }),
	ligneQuestie("q_trajets_carte", "carte", "patrouilles", "waypointMapEnabled", TRAJETS, "Trajets des PNJ qui se déplacent",
		"une ligne qui suit le chemin de ronde d'un PNJ", "NativeOptionsMap.lua:22-27,60-68 ; Map/Waypoints/QuestieWaypoints.lua:179"),
	ligneQuestie("q_trajets_minimap", "minimap", "patrouilles", "waypointMinimapEnabled", TRAJETS, "Trajets des PNJ qui se déplacent",
		"une ligne qui suit le chemin de ronde d'un PNJ, sur la minimap", "NativeOptionsMap.lua:22-27,69-77 ; Map/Waypoints/QuestieWaypoints.lua:179"),

	-- PNJ de service : Questie (carte et minimap) et OpenMap (carte) ----------------
	pnjQuestie("q_vol", "vol", "Flight Master", "Maîtres de vol", "une botte ailée à l'endroit du maître de vol"),
	ligneOpenMap("om_vol", "vol", "flight", "Maîtres de vol", "une icône de monture volante à l'endroit du maître de vol", "218-219"),
	pnjQuestie("q_reparateurs", "reparateurs", "Repair", "Réparateurs", "une enclume à l'endroit des PNJ qui réparent"),
	pnjOpenMap("om_reparateurs", "reparateurs", "repair", "Réparateurs", "une enclume à l'endroit des PNJ qui réparent"),
	pnjQuestie("q_aubergistes", "aubergistes", "Innkeeper", "Aubergistes", "une icône d'auberge"),
	pnjOpenMap("om_aubergistes", "aubergistes", "innkeeper", "Aubergistes", "une icône d'auberge"),
	pnjQuestie("q_banquiers", "banquiers", "Banker", "Banquiers", "une icône de banque"),
	pnjOpenMap("om_banquiers", "banquiers", "banker", "Banquiers", "une icône de banque"),
	pnjQuestie("q_courrier", "courrier", "Mailbox", "Boîtes aux lettres", "une enveloppe à l'endroit de chaque boîte"),
	pnjOpenMap("om_courrier", "courrier", "mailbox", "Boîtes aux lettres", "une enveloppe à l'endroit de chaque boîte"),
	pnjQuestie("q_encheres", "encheres", "Auctioneer", "Commissaires-priseurs", "une icône d'hôtel des ventes"),
	pnjOpenMap("om_encheres", "encheres", "auctioneer", "Commissaires-priseurs", "une icône d'hôtel des ventes"),
	pnjQuestie("q_classe", "classe", "Class Trainer", "Maîtres de ma classe", "un livre à l'endroit des maîtres de ta classe"),
	pnjOpenMap("om_classe", "classe", "classTrainer", "Maîtres de ma classe", "un livre à l'endroit des maîtres de ta classe"),
	{ id = "q_metier", addon = "Questie", nom = "Questie", lieu = "deux", groupe = "metier",
		clair = "Maîtres des métiers que je connais", exemple = "une icône à l'endroit des maîtres de tes métiers",
		partiel = true, nuance = "seulement les métiers que tu as appris ; les autres se choisissent un par un dans le menu de Questie",
		niveau = "B", chemin = questie("townsfolkKnownProfessions"), affiche = true, masque = false,
		apres = { { questie = "QuestieMenu", methode = "RefreshKnownProfessionTrainers", requis = true } },
		ouvrir = OPTIONS_QUESTIE, ou = "son bouton de minimap", maitres = MAITRES_QUESTIE,
		preuve = "Questie/Modules/QuestieMenu/QuestieMenu.lua:266-275,341-344 ; Options/QuestieOptionsDefaults.lua:203" },
	pnjOpenMap("om_metier", "metier", "profTrainer", "Maîtres de métier", "une icône à l'endroit de tous les maîtres de métier"),
	pnjQuestie("q_armes", "armes", "Weapon Master", "Maîtres d'armes", "une icône à l'endroit des maîtres d'armes"),
	pnjQuestie("q_ecuries", "ecuries", "Stable Master", "Maîtres des écuries", "une icône à l'endroit des maîtres des écuries", "47"),
	pnjOpenMap("om_ecuries", "ecuries", "stable", "Maîtres des écuries", "une icône à l'endroit des maîtres des écuries"),
	pnjQuestie("q_esprits", "esprits", "Spirit Healer", "Esprits guérisseurs", "un ange à l'endroit de chaque cimetière"),
	pnjOpenMap("om_esprits", "esprits", "spirit", "Esprits guérisseurs", "un petit fantôme à l'endroit de chaque cimetière"),
	pnjQuestie("q_pierres", "pierres", "Meeting Stones", "Pierres de rencontre", "une pierre devant chaque donjon, avec ses niveaux"),
	pnjOpenMap("om_rares", "rares", "rare", "Monstres rares", "une tête de mort à l'endroit des monstres rares"),

	-- Marchands : OpenMap les montre tous d'un bloc (carte), Questie par sorte (carte et minimap) ---
	pnjOpenMap("om_vendeurs", "vendeurs", "vendor", "Tous les marchands", "un petit sac à l'endroit de chaque marchand, quelle que soit sa sorte"),
	marchandQuestie("q_m_nourriture", "Food", "nourriture", "Nourriture", "Marchands de nourriture",
		"un pain à l'endroit des marchands de nourriture", A_MON_NIVEAU, "361-371,390-397"),
	marchandQuestie("q_m_boissons", "Drink", "boisson", "Boissons", "Marchands de boissons",
		"une fiole d'eau à l'endroit des marchands de boissons", A_MON_NIVEAU, "361-371,390-397"),
	marchandQuestie("q_m_munitions", "Ammo", "munitions", "Munitions", "Marchands de munitions",
		"une icône de munitions à l'endroit des marchands de flèches et de balles", A_MON_NIVEAU, "353-359,390-397"),
	marchandQuestie("q_m_composants", "Reagents", "composants", "Composants", "Marchands de composants",
		"une icône à l'endroit des marchands de composants de sorts", nil, "285-302"),
	marchandQuestie("q_m_poisons", "Poisons", "poisons", "Poisons", "Marchands de poisons",
		"une icône à l'endroit des marchands de poisons", nil, "304-308"),
	marchandQuestie("q_m_sacs", "Bags", "sacs", "Sacs", "Marchands de sacs",
		"une bourse à l'endroit des marchands de sacs", nil, "320"),
	marchandQuestie("q_m_potions", "Potions", "potions", "Potions", "Marchands de potions",
		"une potion à l'endroit des marchands de potions de soins et de mana", nil, "321-324"),
	marchandQuestie("q_m_fournitures", "Trade Goods", "fournitures", "Fournitures de métier", "Marchands de fournitures de métier",
		"une bobine de fil à l'endroit des marchands de fournitures d'artisanat", nil, "310-319"),
	marchandQuestie("q_m_familier", "Pet Food", "familier", "Nourriture de familier", "Marchands de nourriture pour familier",
		"une icône à l'endroit des marchands qui vendent ce que mange ton familier",
		"seulement pour un chasseur, selon ce que mange son familier", "254-273,342-351,378-380"),

	-- Donjons, transports -----------------------------------------------------------
	ligneOpenMap("om_donjons", "donjons", "icons", "Entrées de donjon et de raid", "une porte à l'entrée de chaque donjon", "215 ; WorldMap.lua:26"),
	{ id = "dj_carte", addon = "ForeverDungeonJournal", nom = "Dungeon Journal", lieu = "carte", groupe = "carteDonjon",
		clair = "Carte du donjon à la place de la carte du monde", exemple = "dans un donjon, la carte (M) montre le plan du donjon et ses boss",
		niveau = "A", chemin = { "ForeverDungeonJournalDB", "worldMapOverlay" }, affiche = true, masque = false, absent = "affiche",
		bascule = { objet = { "ForeverDungeonJournal_NS" }, methode = "ToggleWorldMapOverlay" },
		preuve = "ForeverDungeonJournal/Systems/WorldMapOverlay.lua:25,601-606 ; SettingsPanel.lua:265-271 ; Core/Bootstrap.lua:7" },
	ligneOpenMap("om_carte_donjon", "carteDonjon", "dungeonInside", "Carte du donjon à la place de la carte du monde",
		"dans un donjon, la carte (M) montre le plan du donjon", "252 ; Dungeons.lua:28"),
	ligneOpenMap("om_bateaux", "transports", "boats", "Quais des bateaux", "un bateau à l'endroit de chaque quai", "216 ; WorldMap.lua:27"),
	ligneOpenMap("om_zeppelins", "transports", "zeppelins", "Tours des zeppelins", "un zeppelin à l'endroit de chaque tour", "217 ; WorldMap.lua:28"),
	ligneOpenMap("om_routes", "transports", "routes", "Trajets des bateaux et des zeppelins", "une ligne entre deux quais ou deux tours", "221 ; WorldMap.lua:39"),

	-- Récolte, livres, équipement -----------------------------------------------------
	{ id = "fc_carte", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "carte", groupe = "recolte",
		clair = "Minerais et herbes", exemple = "une petite icône à chaque filon ou plante connue",
		niveau = "B", chemin = compagnon("gather_worldmap"), affiche = true, masque = false, absent = "affiche",
		apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC, maitres = MAITRES_FC,
		preuve = "ForeverCompanion/Options.lua:672-675 ; GatherMap.lua:276,777-782 ; Config.lua:18" },
	{ id = "fc_minimap", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "minimap", groupe = "recolte",
		clair = "Minerais et herbes", exemple = "une petite icône à chaque filon ou plante connue autour de toi",
		niveau = "B", chemin = compagnon("gather_minimap"), affiche = true, masque = false, absent = "affiche",
		apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC, maitres = MAITRES_FC,
		preuve = "ForeverCompanion/Options.lua:676 ; GatherMap.lua:549,777-782 ; Config.lua:18" },
	{ id = "fc_coffres", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "deux", groupe = "tresors",
		clair = "Coffres au trésor", exemple = "une icône de coffre aux endroits connus",
		nuance = "sur la minimap, seulement si les minerais et herbes y sont affichés",
		niveau = "B", chemin = compagnon("gather_chests"), affiche = true, masque = false, absent = "masque",
		apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC, maitres = MAITRES_FC,
		preuve = "ForeverCompanion/Options.lua:680-682 ; GatherMap.lua:95 ; Config.lua:20" },
	{ id = "fc_poissons", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "deux", groupe = "tresors",
		clair = "Bancs de poissons", exemple = "une icône de poisson aux bancs connus",
		nuance = "sur la minimap, seulement si les minerais et herbes y sont affichés",
		niveau = "B", chemin = compagnon("gather_fish"), affiche = true, masque = false, absent = "masque",
		apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC, maitres = MAITRES_FC,
		preuve = "ForeverCompanion/Options.lua:683-684 ; GatherMap.lua:96 ; Config.lua:20" },
	-- Books on Map : pas de fonction publique, mais sa commande « /bom toggle » inverse le réglage et
	-- redessine ; c'est elle qu'on appelle. Réglage inversé : la clé dit « caché ».
	{ id = "bom_carte", addon = "Books_on_map_Forever", nom = "Books on Map", lieu = "carte", groupe = "livres",
		clair = "Livres qu'il me manque", exemple = "un livre à l'endroit de chaque ouvrage pas encore ramassé",
		attention = "Books on Map écrit une ligne dans le chat à chaque changement",
		niveau = "A", chemin = { "BooksOnMapForeverDB", "hidden" }, affiche = false, masque = true, absent = "affiche",
		bascule = { slash = "BOOKSONMAP", texte = "toggle" }, ouvrir = OPTIONS_LIVRES,
		preuve = "Books_on_map_Forever/Core/Commands.lua:43-50 ; modules/Map.lua:210 ; Options.lua:141,417 ; Core/Core.lua:90-91" },
	-- Sur la minimap, l'addon relit ce réglage 20 fois par seconde : l'écrire suffit. Sa case écrit
	-- « vrai » pour cacher et « rien » pour montrer : on fait de même.
	{ id = "bom_minimap", addon = "Books_on_map_Forever", nom = "Books on Map", lieu = "minimap", groupe = "livres",
		clair = "Livres qu'il me manque", exemple = "un livre sur la minimap quand un ouvrage est tout près",
		niveau = "B", chemin = { "BooksOnMapForeverDB", "hideMinimapPins" }, affiche = false, masque = true, absent = "affiche",
		ecritNil = "affiche", ouvrir = OPTIONS_LIVRES,
		preuve = "Books_on_map_Forever/modules/MinimapPins.lua:7,67,114-122 ; Options.lua:143,422" },
	-- Réglage inversé : la clé dit « cacher ». false ou absente = affiché.
	{ id = "gq_carte", addon = "GearQuestForever", nom = "GearQuest", lieu = "carte", groupe = "equipement",
		clair = "Où trouver l'équipement que je suis", exemple = "une icône à l'endroit de chaque objet suivi dans GearQuest",
		niveau = "B", chemin = { "GearQuestForeverDB", "settings", "hideMapPins" }, affiche = false, masque = true, absent = "affiche",
		apres = { { objet = { "GearQuest", "Pins" }, methode = "Sync", soi = true, requis = true } },
		preuve = "GearQuestForever/Log.lua:13714-13716 ; Pins.lua:416-419,510-531 ; Core.lua:11" },

	-- Joueurs, coordonnées, zones, exploration -----------------------------------------
	ligneOpenMap("om_fleche", "joueurs", "playerArrow", "Ma flèche", "la flèche qui montre où tu es", "222 ; WorldMap.lua:31,2017"),
	ligneOpenMap("om_groupe", "joueurs", "group", "Membres de mon groupe ou de mon raid", "un point par compagnon de groupe", "224 ; Nav.lua:20,757"),
	ligneOpenMap("om_amis", "joueurs", "friends", "Mes amis", "un point par ami qui utilise aussi OpenMap", "225 ; Friends.lua:28,643"),
	ligneOpenMap("om_guilde", "joueurs", "guild", "Membres de ma guilde", "un point par membre de guilde qui utilise aussi OpenMap", "226 ; Friends.lua:29,643"),
	{ id = "q_coord_carte", addon = "Questie", nom = "Questie", lieu = "carte", groupe = "coordonnees",
		clair = "Mes coordonnées et celles du curseur", exemple = "« Cursor: 42.1 X, 63.5 Y | Player: … » dans le titre de la carte",
		niveau = "B", chemin = questie("mapCoordinatesEnabled"), affiche = true, masque = false,
		apres = { { questie = "QuestieCoords", methode = "ResetMapText", soi = true, quand = "masque" },
			{ questie = "QuestieCoords", methode = "ResetMiniWorldMapText", soi = true, quand = "masque" } },
		ouvrir = OPTIONS_QUESTIE,
		preuve = "Questie/Modules/Options/NativeOptions/NativeOptionsGeneral.lua:273-287 ; QuestieCoordinates.lua:52,80,132-139" },
	ligneOpenMap("om_coord", "coordonnees", "coords", "Mes coordonnées et celles du curseur", "une barre de coordonnées sur la carte", "306 ; Extras.lua:18,232"),
	{ id = "q_coord_minimap", addon = "Questie", nom = "Questie", lieu = "minimap", groupe = "coordonnees",
		clair = "Mes coordonnées", exemple = "« (42, 63) » devant le nom de la zone, au-dessus de la minimap",
		niveau = "B", chemin = questie("minimapCoordinatesEnabled"), affiche = true, masque = false,
		apres = { { questie = "QuestieCoords", methode = "ResetMinimapText", soi = true, quand = "masque" } },
		ouvrir = OPTIONS_QUESTIE,
		preuve = "Questie/Modules/Options/NativeOptions/NativeOptionsGeneral.lua:288-302 ; QuestieCoordinates.lua:52,74,132-143" },
	ligneOpenMap("om_niveaux", "zones", "zoneLevels", "Niveaux de la zone", "« 10-20 » sous le nom de la zone survolée", "305 ; Extras.lua:19,260"),
	{ id = "fc_niveaux", addon = "ForeverCompanion", nom = "Forever Companion", lieu = "carte", groupe = "zones",
		clair = "Niveaux de récolte de la zone", exemple = "les niveaux de minage et d'herboristerie demandés, sous le nom de la zone",
		niveau = "B", chemin = compagnon("map_gather"), affiche = true, masque = false, absent = "affiche",
		apres = { { objet = { "ForeverCompanion" }, methode = "RefreshMapLevels", soi = true, requis = true } }, ouvrir = OPTIONS_FC,
		preuve = "ForeverCompanion/Options.lua:665-668 ; MapLevels.lua:161,305 ; Config.lua:15" },
	ligneOpenMap("om_explorer", "explorer", "explore", "Lieux qu'il me reste à découvrir", "un repère à chaque lieu pas encore visité", "297-299 ; Explore.lua:18,38"),
	{ id = "om_brouillard", addon = "OpenMap", nom = "OpenMap", lieu = "carte", groupe = "explorer",
		clair = "Zones pas encore explorées", exemple = "les régions inconnues montrées, assombries ou cachées",
		niveau = "C", ouvrir = OPTIONS_OPENMAP, ou = "son menu, onglet de l'apparence : trois choix, et un réglage par personnage",
		preuve = "OpenMap/Map/WorldMap.lua:43,1753-1769 ; Panel.lua:287-296" },

	-- Le jeu lui-même (réglages tenus par le noyau : rendus quand on coupe le module) ------
	{ id = "jeu_fondu", nom = "Le jeu", lieu = "carte", groupe = "jeu",
		clair = "Carte transparente quand je marche", exemple = "la carte ouverte devient à moitié transparente dès que tu avances",
		niveau = "J", cvar = "mapFade", affiche = "1", masque = "0", mots = ACTIVE,
		preuve = "Blizzard_WorldMap/Blizzard_WorldMap.lua:389 ; sonde du 22/11/2026 (docs/questions-ouvertes.md)" },
	{ id = "jeu_rotation", nom = "Le jeu", lieu = "minimap", groupe = "jeu",
		clair = "Minimap qui tourne avec moi", exemple = "la minimap pivote pour que le haut soit toujours devant toi",
		niveau = "J", cvar = "rotateMinimap", affiche = "1", masque = "0", mots = ACTIVE,
		preuve = "Blizzard_Minimap/Camelot/Minimap.lua:21,32,96 ; lu aussi par Books_on_map_Forever/modules/MinimapPins.lua:72" },
}
-- `maitres = false` (q_tout) : posé par ligneQuestie pour dire « aucun ».
for _, source in ipairs(C.liste) do
	if source.maitres == false then source.maitres = nil end
end

-- Dans un groupe « distinctes », chaque ligne est une chose à part : elle a sa rangée, donc son
-- icône (sinon celle du groupe) et, si son nom est long, un nom court (le nom entier reste dans
-- l'infobulle).
local RANGEES = {
	q_carte = { court = "Questie sur la carte" },
	q_minimap = { court = "Questie sur la minimap" },
	fc_recolte = { icone = "herbe" },
	q_repetables = { icone = "repetable" },
	q_evenement = { icone = "fete", court = "Quêtes des fêtes" },
	q_donjon = { icone = "donjon" },
	q_raid = { icone = "raid" },
	q_jcj = { icone = "jcj", court = "Quêtes JcJ" },
	q_objets = { icone = "butin", court = "Quêtes lancées par un objet" },
	q_inexplore = { court = "Quêtes en zone inexplorée" },
	q_continent = { court = "Quêtes sur un continent" },
	om_zeppelins = { icone = "zeppelin" },
	om_routes = { icone = "route", court = "Trajets des bateaux" },
	fc_poissons = { icone = "poisson" },
	om_groupe = { icone = "point", court = "Mon groupe ou mon raid" },
	om_amis = { icone = "amis" },
	om_guilde = { icone = "point", court = "Ma guilde" },
	fc_niveaux = { icone = "herbe", court = "Niveaux de récolte" },
	om_explorer = { court = "Lieux à découvrir" },
	om_brouillard = { icone = "loupe", court = "Zones inexplorées" },
	jeu_fondu = { court = "Transparence en marche" },
	jeu_rotation = { icone = "fleche", court = "Minimap qui tourne" },
}
for _, source in ipairs(C.liste) do
	local rangee = RANGEES[source.id]
	if rangee then source.icone, source.court = rangee.icone, rangee.court end
end

---------------------------------------------------------------------------
-- Tailles et distances : des réglages à crans (un nombre, borné), pas des interrupteurs
---------------------------------------------------------------------------
-- Un cran :
--   id, addon, nom, lieu, clair, exemple, preuve, apres, ouvrir : comme une ligne de C.liste
--   chemin   : où l'addon range ce nombre ; defaut : sa valeur quand la clé est absente
--   valeurs  : la liste des valeurs que l'addon propose (son menu déroulant) ; ou bien
--   mini, maxi, pas, decimales : bornes (dans celles de l'addon), pas d'un clic, arrondi
--   unite    : "pourcent", "px", "m", "zoom" (0 = automatique) ou "brut"
--   effet    : quand le changement se voit, s'il ne se voit pas tout de suite
local ECHELLES_QUESTIE = "Questie/Modules/Options/NativeOptions/NativeOptionsIcons.lua:"
local function echelleQuestie(id, lieu, cle, defaut, methode, clair, exemple, preuve)
	return { id = id, addon = "Questie", nom = "Questie", lieu = lieu, clair = clair, exemple = exemple, chemin = questie(cle),
		defaut = defaut, mini = 0.1, maxi = 4, pas = 0.1, decimales = 2, unite = "pourcent",
		apres = { { questie = "QuestieMap", methode = methode, soi = true, requis = true } }, ouvrir = OPTIONS_QUESTIE,
		preuve = ECHELLES_QUESTIE .. preuve .. " (de 0.01 à 4) ; Map/QuestieMap.lua:191-218 ; Options/QuestieOptionsDefaults.lua:31-34" }
end
local function cranOpenMap(id, cle, maxi, pas, unite, clair, exemple, preuve)
	return { id = id, addon = "OpenMap", nom = "OpenMap", lieu = "carte", clair = clair, exemple = exemple,
		chemin = { "OpenMap", "modules", "worldmap", "db", cle }, defaut = unite == "zoom" and 0 or 1,
		mini = unite == "zoom" and 0 or 0.6, maxi = maxi, pas = pas, decimales = 2, unite = unite,
		apres = { OPENMAP }, ouvrir = OPTIONS_OPENMAP, preuve = "OpenMap/Map/" .. preuve .. " ; WorldMap.lua:2018-2023" }
end
local function cranCompagnon(id, lieu, cle, defaut, valeurs, unite, clair, exemple, preuve)
	return { id = id, addon = "ForeverCompanion", nom = "Forever Companion", lieu = lieu, clair = clair, exemple = exemple,
		chemin = compagnon(cle), defaut = defaut, valeurs = valeurs, unite = unite, apres = { FC_RECOLTE }, ouvrir = OPTIONS_FC,
		preuve = "ForeverCompanion/Options.lua:" .. preuve .. ",672 ; GatherMap.lua:213,575-576,777" }
end
C.crans = {
	echelleQuestie("t_q_carte", "carte", "globalScale", 0.6, "RescaleIcons", "Taille des icônes de quête",
		"les icônes de quête de Questie, plus grosses ou plus petites sur la carte", "579-595"),
	echelleQuestie("t_q_pnj_carte", "carte", "globalTownsfolkScale", 0.6, "RescaleTownsfolkIcons", "Taille des icônes de PNJ",
		"les icônes de PNJ de Questie (réparateurs, maîtres de vol…) sur la carte", "613-629"),
	cranOpenMap("t_om_taille", "iconScale", 2, 0.1, "pourcent", "Taille des icônes",
		"toutes les icônes d'OpenMap, plus grosses ou plus petites", "WorldMap.lua:35,71 (de 0.6 à 2) ; Panel.lua:1525-1527"),
	cranOpenMap("t_om_zoom", "iconsFrom", 20, 0.5, "zoom", "Zoom où les icônes apparaissent",
		"les icônes d'OpenMap ne se montrent qu'une fois la carte agrandie à ce point ; Auto : chacune à son propre zoom",
		"WorldMap.lua:34,69 (de 0 à 20, pas de 0.5) ; Panel.lua:1519-1521"),
	cranOpenMap("t_om_fleche", "playerArrowScale", 2.5, 0.1, "pourcent", "Taille de ma flèche",
		"la flèche qui montre où tu es", "WorldMap.lua:32,73 (de 0.6 à 2.5) ; Panel.lua:1531-1533"),
	cranCompagnon("t_fc_carte", "carte", "gather_icon_size", 10, { 6, 8, 10, 12, 14, 16, 18, 20, 24, 28 }, "px",
		"Taille des minerais et herbes", "les icônes de récolte sur la carte", "711"),
	{ id = "t_bom_carte", addon = "Books_on_map_Forever", nom = "Books on Map", lieu = "carte", clair = "Taille des livres",
		exemple = "les icônes de livre sur la carte", chemin = { "BooksOnMapForeverDB", "pinSize" }, defaut = 20,
		mini = 10, maxi = 40, pas = 2, decimales = 0, unite = "px", ouvrir = OPTIONS_LIVRES,
		effet = "se voit à la prochaine ouverture de la carte, ou dès que tu zoomes",
		preuve = "Books_on_map_Forever/modules/Options.lua:404-419 (de 10 à 40) ; Map.lua:6,218,269,290 ; Core/Core.lua:90-91" },

	echelleQuestie("t_q_minimap", "minimap", "globalMiniMapScale", 0.7, "RescaleIcons", "Taille des icônes de quête",
		"les icônes de quête de Questie, plus grosses ou plus petites sur la minimap", "596-612"),
	echelleQuestie("t_q_pnj_minimap", "minimap", "globalMiniMapTownsfolkScale", 0.7, "RescaleTownsfolkIcons", "Taille des icônes de PNJ",
		"les icônes de PNJ de Questie sur la minimap", "630-646"),
	-- Questie relit ces deux nombres en continu (Map/QuestieMap.lua:239,764-788) : les écrire suffit.
	{ id = "t_q_fondu", addon = "Questie", nom = "Questie", lieu = "minimap", clair = "Distance où les icônes s'estompent",
		exemple = "plus loin que cette distance, les icônes de Questie pâlissent sur la minimap ; plus le nombre est grand, plus elles restent nettes loin",
		chemin = questie("fadeLevel"), defaut = 20, mini = 10, maxi = 100, pas = 5, decimales = 0, unite = "brut", ouvrir = OPTIONS_QUESTIE,
		preuve = ECHELLES_QUESTIE .. "514-528 (de 10 à 100) ; Map/QuestieMap.lua:776-780 ; Options/QuestieOptionsDefaults.lua:35" },
	{ id = "t_q_pres", addon = "Questie", nom = "Questie", lieu = "minimap", clair = "Estompage tout près de moi",
		exemple = "plus près que cette distance, les icônes de Questie pâlissent pour ne pas cacher ta flèche ; 0 : jamais",
		chemin = questie("fadeOverPlayerDistance"), defaut = 5, mini = 0, maxi = 20, pas = 1, decimales = 1, unite = "brut", ouvrir = OPTIONS_QUESTIE,
		preuve = ECHELLES_QUESTIE .. "541-555 (de 0 à 20, pas de 0.5) ; Map/QuestieMap.lua:781-782 ; Options/QuestieOptionsDefaults.lua:38" },
	cranCompagnon("t_fc_minimap", "minimap", "gather_minimap_size", 8, { 4, 6, 8, 10, 12, 14, 16, 18, 20 }, "px",
		"Taille des minerais et herbes", "les icônes de récolte sur la minimap", "712"),
	cranCompagnon("t_fc_portee", "minimap", "gather_track_dist", 100, { 0, 50, 75, 100, 125, 150 }, "m",
		"Distance de l'anneau de détection", "plus près que cette distance, l'icône de récolte devient un anneau de couleur ; Jamais : pas d'anneau", "690-698"),
	-- Sur la minimap, Books on Map relit sa taille 20 fois par seconde (modules/MinimapPins.lua:67-74).
	{ id = "t_bom_minimap", addon = "Books_on_map_Forever", nom = "Books on Map", lieu = "minimap", clair = "Taille des livres",
		exemple = "les icônes de livre sur la minimap", chemin = { "BooksOnMapForeverDB", "minimapPinSize" }, defaut = 14,
		mini = 8, maxi = 30, pas = 2, decimales = 0, unite = "px", ouvrir = OPTIONS_LIVRES,
		preuve = "Books_on_map_Forever/modules/Options.lua:404-424 (de 8 à 30) ; MinimapPins.lua:6,74" },
}

-- Ce qui n'existe pas : dit en une ligne grisée, pour que le joueur ne cherche pas. Lu le
-- 22/11/2026 : aucune clé de distance ni de zoom dans les réglages de ces addons pour cet endroit
-- (Questie : QuestieOptionsDefaults.lua:11-38 ; Forever Companion : Config.lua:15-21 ; Books on
-- Map : modules/Options.lua:429-449).
C.SANS_DISTANCE = {
	carte = { addons = { { "Questie", "Questie" }, { "ForeverCompanion", "Forever Companion" }, { "Books_on_map_Forever", "Books on Map" } },
		texte = "%s : pas de réglage de distance sur la carte, seulement la taille." },
	minimap = { addons = { { "ForeverCompanion", "Forever Companion" }, { "Books_on_map_Forever", "Books on Map" } },
		texte = "%s : pas de distance d'affichage à régler, ils montrent tout ce qui tient dans la minimap." },
}

function C.CranParId(id)
	for _, cran in ipairs(C.crans) do
		if cran.id == id then return cran end
	end
	return nil
end

function C.CransDeLOnglet(onglet)
	local crans = {}
	for _, cran in ipairs(C.crans) do
		if cran.lieu == onglet or cran.lieu == "deux" then crans[#crans + 1] = cran end
	end
	return crans
end

local function arrondir(valeur, decimales)
	return tonumber(("%." .. (decimales or 0) .. "f"):format(valeur))
end

-- La valeur un cran plus haut (sens = 1) ou plus bas (sens = -1) ; nil si on est déjà au bout.
-- Jamais hors des bornes, et jamais dans le mauvais sens (une valeur déjà hors bornes n'y est
-- ramenée que par le bouton qui va dans ce sens).
function C.CranSuivant(cran, valeur, sens)
	if type(valeur) ~= "number" or valeur ~= valeur then return nil end
	if cran.valeurs then
		if sens > 0 then
			for _, v in ipairs(cran.valeurs) do
				if v > valeur then return v end
			end
		else
			for i = #cran.valeurs, 1, -1 do
				if cran.valeurs[i] < valeur then return cran.valeurs[i] end
			end
		end
		return nil
	end
	local nouvelle = arrondir(valeur + sens * cran.pas, cran.decimales)
	if nouvelle > cran.maxi then nouvelle = cran.maxi end
	if nouvelle < cran.mini then nouvelle = cran.mini end
	if (sens > 0 and nouvelle <= valeur) or (sens < 0 and nouvelle >= valeur) then return nil end
	return nouvelle
end

-- La valeur d'un cran, écrite pour le joueur.
function C.TexteCran(cran, valeur)
	if type(valeur) ~= "number" then return "?" end
	if cran.unite == "pourcent" then return ("%d %%"):format(math.floor(valeur * 100 + 0.5)) end
	if cran.unite == "px" then return ("%d px"):format(valeur) end
	if cran.unite == "m" then
		if valeur == 0 then return "Jamais" end
		return ("%d m"):format(valeur)
	end
	if cran.unite == "zoom" then
		if valeur == 0 then return "Auto" end
		return "x " .. tostring(arrondir(valeur, 2))
	end
	return tostring(arrondir(valeur, cran.decimales))
end

-- L'infobulle d'un cran : titre, puis lignes.
function C.PresenterCran(cran, etat, pret)
	local lignes = { "On règle : " .. cran.exemple .. "." }
	if etat ~= "ok" then
		lignes[#lignes + 1] = "zant ne trouve pas ce réglage : il se règle dans les options de " .. cran.nom .. "."
	elseif not pret then
		lignes[#lignes + 1] = "Se règle dans les options de " .. cran.nom .. "."
	else
		if cran.valeurs then
			lignes[#lignes + 1] = "De " .. C.TexteCran(cran, cran.valeurs[1]):lower() .. " à " .. C.TexteCran(cran, cran.valeurs[#cran.valeurs]) .. "."
		else
			lignes[#lignes + 1] = "De " .. C.TexteCran(cran, cran.mini):lower() .. " à " .. C.TexteCran(cran, cran.maxi) .. "."
		end
		if cran.effet then lignes[#lignes + 1] = "Le changement " .. cran.effet .. "." end
	end
	return cran.nom .. " : " .. cran.clair, lignes
end
-- Non retenus, faute de preuve ou parce que ce ne sont pas des affichages à cacher : le pistage
-- (C_Minimap.SetTracking : rien ne dit qu'il ne lance pas un sort), le zoom de la minimap, la carte
-- réduite (miniWorldMap, tenue par le bouton de la carte et par OpenMap). Marchands par sorte :
-- seul Questie sait le faire ; OpenMap n'a qu'une sorte « vendor » pour tous (Map/Townsfolk.lua:
-- 13-39), Forever Companion ne dessine aucun marchand (GatherMap.lua, Config.lua:13-21). Les PNJ de
-- Questie absents de Forever (coiffeur, transmogrification, retouche…) ne sont pas proposés
-- (Townsfolk.lua:150-152 ; Expansions.lua:12). Forever Goal Tracker, Attune, LFG Forever et Keep or Toss ne
-- dessinent rien sur la carte ni sur la minimap (un bouton de minimap seulement).

---------------------------------------------------------------------------
-- Lecture d'état (pure : la racine est donnée par l'appelant)
---------------------------------------------------------------------------

-- L'état que donne une valeur de réglage : "affiche", "masque" ou "inconnu".
function C.EtatDeValeur(source, valeur)
	if valeur == nil then return source.absent or "inconnu" end
	if valeur == source.masque then return "masque" end
	if valeur == source.affiche then return "affiche" end
	return "inconnu"
end

-- La valeur à écrire pour amener une source à l'état voulu. En toutes lettres, jamais
-- « a and b or c » : faux dès que la valeur « affiché » est false (réglages inversés).
function C.ValeurPour(source, voulu)
	if source.ecritNil == voulu then return nil end
	if voulu == "affiche" then return source.affiche end
	return source.masque
end

-- État d'une source d'addon : "non_charge", "sans_objet" (l'addon n'a pas, pour ce personnage, ce
-- que la ligne montrerait), "affiche", "masque" ou "inconnu" ; puis la valeur lue.
function C.Etat(source, racine, charge)
	if not charge then return "non_charge" end
	if source.existe then
		local liste = S.Suivre(racine, source.existe)
		if type(liste) ~= "table" then return "sans_objet" end
	end
	if not source.chemin then return "inconnu" end
	local valeur, trouve = S.Suivre(racine, source.chemin)
	if not trouve then return "inconnu" end
	return C.EtatDeValeur(source, valeur), valeur
end

function C.ParId(id)
	for _, source in ipairs(C.liste) do
		if source.id == id then return source end
	end
	return nil
end

-- Le mot qui dit l'état d'une ligne.
function C.Mot(source, etat)
	if source.mots and source.mots[etat] then return source.mots[etat] end
	if etat == "affiche" then return "Affiché" end
	return "Caché"
end

-- L'argument d'un appel de redessin, quand il en veut un : vrai si la ligne devient affichée.
-- Renvoie : il y a un argument, sa valeur.
function C.Argument(appel, etat)
	if appel.arg == "affiche" then return true, etat == "affiche" end
	if appel.arg == "vrai" then return true, true end
	if appel.argument ~= nil then return true, appel.argument end
	return false
end

---------------------------------------------------------------------------
-- Pour la page
---------------------------------------------------------------------------

-- Les sources d'un onglet ("carte" ou "minimap") ; une source « deux » est dans les deux.
function C.DeLOnglet(onglet)
	local sources = {}
	for _, source in ipairs(C.liste) do
		if source.lieu == onglet or source.lieu == "deux" then sources[#sources + 1] = source end
	end
	return sources
end

-- Les interrupteurs généraux dont dépend une source sur cet onglet (liste d'ids).
function C.Maitres(source, onglet)
	local ids = {}
	local maitres = source.maitres or {}
	for _, id in ipairs(maitres.tous or {}) do ids[#ids + 1] = id end
	for _, id in ipairs(maitres[onglet] or {}) do ids[#ids + 1] = id end
	return ids
end

-- Ce qu'on voit réellement sur cet onglet : une ligne « affichée » dont un interrupteur général
-- est caché ne se voit pas. Renvoie { [id] = état réel }, puis { [id] = la source qui la coupe }.
function C.Effectifs(etats, onglet)
	local effectifs, coupes = {}, {}
	for _, source in ipairs(C.liste) do
		local etat = etats[source.id]
		if etat == "affiche" then
			for _, id in ipairs(C.Maitres(source, onglet)) do
				if etats[id] == "masque" then
					etat, coupes[source.id] = "masque", C.ParId(id)
					break
				end
			end
		end
		effectifs[source.id] = etat
	end
	return effectifs, coupes
end

-- Les membres d'un groupe sur un onglet, dans l'ordre de la table : { source, partiel, nuance }.
function C.Membres(groupe, onglet)
	local membres = {}
	for _, source in ipairs(onglet and C.DeLOnglet(onglet) or C.liste) do
		if source.groupe == groupe then
			membres[#membres + 1] = { source = source, partiel = source.partiel == true, nuance = source.nuance }
		end
	end
	return membres
end

-- Double emploi dans ce groupe, parmi ce qui se voit en ce moment : "complet" (au moins deux
-- addons montrent franchement la même chose), "partiel" (ils se recoupent en partie) ou nil ;
-- puis le nombre d'addons concernés. etats : { [id] = état réel }.
function C.Statut(groupe, membres, etats)
	if C.GROUPES[groupe].distinctes then return nil, 0 end
	local francs, tous, nombreFrancs, nombreTous = {}, {}, 0, 0
	for _, membre in ipairs(membres) do
		local qui = membre.source.nom
		if etats[membre.source.id] == "affiche" then
			if not tous[qui] then
				tous[qui] = true
				nombreTous = nombreTous + 1
			end
			if not membre.partiel and not francs[qui] then
				francs[qui] = true
				nombreFrancs = nombreFrancs + 1
			end
		end
	end
	if nombreFrancs >= 2 then return "complet", nombreFrancs end
	if nombreTous >= 2 then return "partiel", nombreTous end
	return nil, nombreTous
end

-- Ce que la page montre pour un onglet, dans l'ordre des groupes :
--   { sorte = "titre", groupe, nom, statut, addons }
--   { sorte = "ligne", source, groupe, partiel, nuance, statut }
--   { sorte = "note", texte }   (à la fin : les addons non chargés)
-- etats : les états réels (C.Effectifs). Un addon non chargé n'a pas de ligne.
function C.Elements(onglet, etats)
	local elements = {}
	local function charge(source)
		return etats[source.id] ~= nil and etats[source.id] ~= "non_charge"
	end
	-- Sans objet pour ce personnage : pas de ligne, et l'addon n'est pas dit « pas chargé » pour autant.
	local function sansObjet(source)
		return etats[source.id] == "sans_objet"
	end
	for _, groupe in ipairs(C.ORDRE_GROUPES) do
		local presents = {}
		for _, membre in ipairs(C.Membres(groupe, onglet)) do
			if charge(membre.source) and not sansObjet(membre.source) then presents[#presents + 1] = membre end
		end
		if #presents > 0 then
			local statut, addons = C.Statut(groupe, presents, etats)
			elements[#elements + 1] = { sorte = "titre", groupe = groupe, nom = C.GROUPES[groupe].nom, statut = statut, addons = addons }
			for _, membre in ipairs(presents) do
				elements[#elements + 1] = { sorte = "ligne", source = membre.source, groupe = groupe,
					partiel = membre.partiel, nuance = membre.nuance, statut = statut }
			end
		end
	end
	local absents, vus = {}, {}
	for _, source in ipairs(C.DeLOnglet(onglet)) do
		if not charge(source) and not vus[source.nom] then
			vus[source.nom] = true
			absents[#absents + 1] = source.nom
		end
	end
	if #absents > 0 then
		elements[#elements + 1] = { sorte = "note", texte = "Pas chargés, donc rien à régler : " .. table.concat(absents, ", ") .. "." }
	end
	return elements
end

-- Le texte d'un titre de groupe : son nom, et le double emploi s'il y en a un.
function C.TitreGroupe(element)
	if element.statut == "complet" then
		return element.nom .. "  |cffffaa00affiché par " .. element.addons .. " addons : tu peux n'en garder qu'un, celui que tu veux|r"
	elseif element.statut == "partiel" then
		return element.nom .. "  |cffffaa00" .. element.addons .. " affichages se recoupent en partie (voir les précisions)|r"
	end
	return element.nom
end

-- Ce qu'une ligne de la page affiche. Pure : tout est donné par l'appelant.
--   etat     : l'état du réglage lui-même ("affiche", "masque", autre : illisible)
--   controle : "interrupteur", "options" (un bouton ouvre les options de l'addon) ou "aucun"
--   pret     : le contrôle est utilisable
--   element  : la ligne de C.Elements, facultatif ; remarque : précision, facultative
--   moduleActif : niveau J, le module « carte » de zant tourne
-- Renvoie { addon, nom, detail, etat, ton, grise } ; ton : "vert", "gris" ou "orange".
function C.Presenter(source, etat, controle, pret, element, remarque, moduleActif)
	local p = { addon = source.nom, nom = source.clair, detail = "On voit : " .. source.exemple .. ".", remarque = remarque }
	if etat == "affiche" then
		p.etat, p.ton = C.Mot(source, etat), "vert"
	elseif etat == "masque" then
		p.etat, p.ton = C.Mot(source, etat), "gris"
	else
		p.etat, p.ton = "Introuvable", "orange"
	end
	if source.lieu == "deux" then p.detail = p.detail .. " Un seul réglage pour la carte et la minimap." end
	if element and element.nuance then
		p.detail = p.detail .. " |cffffd070Précision : " .. element.nuance .. ".|r"
	end
	if source.reload then p.detail = p.detail .. " Prend effet après /reload." end
	if controle == "interrupteur" and pret then
		if etat == "affiche" and not remarque and element and element.statut == "complet" and not element.partiel then
			p.nom = p.nom .. "  |cffffaa00en double|r"
		end
		if remarque then p.nom = p.nom .. "  |cffffaa00(" .. remarque .. ")|r" end
		if source.attention then p.detail = p.detail .. " |cffff9060Attention : " .. source.attention .. ".|r" end
		return p
	end
	-- Lignes que zant ne peut pas régler : grisées, avec l'endroit où ça se règle.
	p.grise = true
	if source.niveau == "J" then
		if etat ~= "affiche" and etat ~= "masque" then
			p.detail = "Ce réglage du jeu n'existe pas sur ce client."
		elseif not moduleActif then
			p.detail = p.detail .. " Pour le changer d'ici, active « " .. C.TITRE_MODULE .. " » dans la page Réglages."
		end
	elseif controle == "options" then
		if etat ~= "affiche" and etat ~= "masque" then p.etat, p.ton = "?", "gris" end
		p.detail = p.detail .. " Se règle dans les options de " .. source.nom .. (source.ou and (" (" .. source.ou .. ")") or "") .. "."
	else
		p.detail = "zant ne trouve pas ce réglage : il se règle dans les options de " .. source.nom .. "."
	end
	return p
end

---------------------------------------------------------------------------
-- La grille de la page : familles repliables, une rangée par chose, une case par addon
---------------------------------------------------------------------------

-- La colonne d'une ligne : celle de son addon, sinon « autre ».
function C.Colonne(source)
	if source.addon and C.NOMS_COLONNES[source.addon] then return source.addon end
	return "autre"
end

-- Ce que la page montre pour un onglet. etats : les états réels (C.Effectifs) ; etatsCrans :
-- { [id de cran] = "ok" | "inconnu" | "non_charge" } ; replis : { [famille] = true } (repliée).
-- Renvoie { familles = { { id, nom, replie, colonnes, rangees, crans, notes } }, note } :
--   rangee : { groupe, nom, entier, icone, statut, addons, titreGroupe, cases = { [colonne] = element }, elements }
--   (element : une ligne de C.Elements) ; note : les addons non chargés.
-- Un groupe ordinaire tient en une rangée (deux cases vertes : un doublon, visible sans texte) ;
-- dans un groupe « distinctes » chaque ligne a sa rangée.
function C.Grille(onglet, etats, etatsCrans, replis)
	replis, etatsCrans = replis or {}, etatsCrans or {}
	local parFamille, note, titre, rangee = {}, nil, nil, nil
	local function famille(id)
		parFamille[id] = parFamille[id] or { rangees = {}, vues = {}, crans = {}, notes = {} }
		return parFamille[id]
	end
	for _, element in ipairs(C.Elements(onglet, etats)) do
		if element.sorte == "titre" then
			titre, rangee = element, nil
		elseif element.sorte == "note" then
			note = element.texte
		else
			local groupe, source = C.GROUPES[element.groupe], element.source
			local f = famille(groupe.famille)
			local colonne = C.Colonne(source)
			if groupe.distinctes or not rangee or rangee.cases[colonne] then
				rangee = { groupe = element.groupe, cases = {}, elements = {} }
				if groupe.distinctes then
					rangee.nom, rangee.entier, rangee.icone = source.court or source.clair, source.clair, source.icone or groupe.icone
					rangee.titreGroupe = groupe.nom
				else
					rangee.nom, rangee.entier, rangee.icone = groupe.court or groupe.nom, groupe.nom, groupe.icone
					rangee.statut, rangee.addons, rangee.titreGroupe = titre.statut, titre.addons, C.TitreGroupe(titre)
				end
				f.rangees[#f.rangees + 1] = rangee
			end
			rangee.cases[colonne] = element
			rangee.elements[#rangee.elements + 1] = element
			f.vues[colonne] = true
		end
	end
	-- Tailles et distances : les crans des addons chargés, puis ce qui n'existe pas.
	local charges = {}
	for _, cran in ipairs(C.CransDeLOnglet(onglet)) do
		local etat = etatsCrans[cran.id]
		if etat ~= nil and etat ~= "non_charge" then
			charges[cran.addon] = true
			local f = famille("tailles")
			f.crans[#f.crans + 1] = cran
		end
	end
	local sans, noms = C.SANS_DISTANCE[onglet], {}
	for _, addon in ipairs(sans and sans.addons or {}) do
		if charges[addon[1]] then noms[#noms + 1] = addon[2] end
	end
	if #noms > 0 then
		local f = famille("tailles")
		f.notes[1] = sans.texte:format(table.concat(noms, ", "))
	end

	local grille = { familles = {}, note = note }
	for _, definition in ipairs(C.FAMILLES) do
		local f = parFamille[definition.id]
		if f then
			local colonnes = {}
			for _, colonne in ipairs(C.COLONNES) do
				if f.vues[colonne] then colonnes[#colonnes + 1] = colonne end
			end
			grille.familles[#grille.familles + 1] = { id = definition.id, nom = definition.nom, replie = replis[definition.id] == true,
				colonnes = colonnes, rangees = f.rangees, crans = f.crans, notes = f.notes }
		end
	end
	return grille
end

-- Le nombre de lettres d'un texte (UTF-8 : les octets de suite d'une lettre accentuée ne comptent pas).
local function lettres(texte)
	local _, nombre = texte:gsub("[^\128-\191]", "")
	return nombre
end
C.Lettres = lettres

local function nomDeRangee(rangee) return rangee.nom end
local function nomDeCran(cran) return cran.clair end

-- Où poser chaque morceau de la grille. Les rangées d'une famille se rangent sur plusieurs
-- colonnes, remplies de haut en bas : autant de colonnes que la largeur le permet SANS COUPER le
-- nom le plus long de la famille.
-- mesures : { entete, rangee, note (hauteurs), colonne (largeur minimale d'une colonne), maximum (colonnes),
--   et, facultatifs, pour compter la place des noms (sans eux : `maximum` colonnes partout) :
--   lettre (largeur estimée d'une lettre), marge (ce qu'une rangée prend hors nom et cases : icône
--   et espaces), case (largeur d'une case d'addon), cran (largeur de « - valeur + »),
--   etroite, maximumEtroit (largeur minimale et nombre maximal de colonnes des rangées),
--   nomDeCran (fonction : le nom affiché pour un cran ; sinon son nom en clair) }
-- Renvoie une liste { sorte = "famille" | "rangee" | "cran" | "note" | "trait", famille, objet, x, y,
-- largeur, colonnes (pour une famille : le nombre de colonnes garnies), largeurColonne (pour une
-- famille : la largeur d'une de ses colonnes), hauteur (pour un trait) }, la hauteur totale, le
-- nombre de colonnes ordinaire, sa largeur.
-- Un « trait » est le fin séparateur vertical entre deux colonnes garnies : il court sur toute la
-- hauteur des rangées (ou des crans) de la famille, au milieu de l'espace entre les deux colonnes.
function C.DisposerGrille(grille, largeur, mesures)
	local function colonnesPour(minimum, maximum)
		return math.max(1, math.min(maximum, math.floor(largeur / minimum)))
	end
	local nombre = colonnesPour(mesures.colonne, mesures.maximum or 3)
	local largeurColonne = math.floor(largeur / nombre)
	-- Les colonnes d'un lot : `fixe` est ce que chaque objet prend en plus de son nom.
	local function colonnesDuLot(objets, nomDe, fixe, minimum, maximum)
		if not mesures.lettre then return nombre end
		local long = 0
		for _, objet in ipairs(objets) do long = math.max(long, lettres(nomDe(objet))) end
		return colonnesPour(math.max(minimum, fixe + math.ceil(long * mesures.lettre)), maximum)
	end
	local marge = mesures.marge or 0
	local places, y = {}, 0
	for _, famille in ipairs(grille.familles) do
		local nombreRangees = colonnesDuLot(famille.rangees, nomDeRangee, marge + #famille.colonnes * (mesures.case or 0),
			mesures.etroite or mesures.colonne, mesures.maximumEtroit or nombre)
		local nombreCrans = colonnesDuLot(famille.crans, mesures.nomDeCran or nomDeCran, marge + (mesures.cran or 0),
			mesures.colonne, mesures.maximum or 3)
		local entete = { sorte = "famille", famille = famille, objet = famille, x = 0, y = y, largeur = largeur, colonnes = 0,
			largeurColonne = math.floor(largeur / nombreRangees) }
		places[#places + 1] = entete
		y = y + mesures.entete
		if not famille.replie then
			for _, lot in ipairs({ { "rangee", famille.rangees, nombreRangees }, { "cran", famille.crans, nombreCrans } }) do
				local objets = lot[2]
				if #objets > 0 then
					local parColonne = math.ceil(#objets / lot[3])
					local largeurLot = math.floor(largeur / lot[3])
					for i, objet in ipairs(objets) do
						local colonne = math.floor((i - 1) / parColonne)
						places[#places + 1] = { sorte = lot[1], famille = famille, objet = objet, x = colonne * largeurLot,
							y = y + ((i - 1) % parColonne) * mesures.rangee, largeur = largeurLot }
					end
					local garnies = math.ceil(#objets / parColonne)
					if lot[1] == "rangee" then entete.colonnes = garnies end
					-- Un objet occupe sa colonne moins 6 : le trait est au milieu de ces 6.
					for colonne = 1, garnies - 1 do
						places[#places + 1] = { sorte = "trait", famille = famille, x = colonne * largeurLot - 3, y = y,
							largeur = 1, hauteur = parColonne * mesures.rangee }
					end
					y = y + parColonne * mesures.rangee
				end
			end
			for _, texte in ipairs(famille.notes) do
				places[#places + 1] = { sorte = "note", famille = famille, objet = texte, x = 0, y = y, largeur = largeur }
				y = y + mesures.note
			end
		end
	end
	if grille.note then
		places[#places + 1] = { sorte = "note", objet = grille.note, x = 0, y = y, largeur = largeur }
		y = y + mesures.note
	end
	return places, y, nombre, largeurColonne
end

-- L'infobulle d'une rangée : son titre, puis une liste de { texte, ton } (ton : "vert", "gris",
-- "orange" ou nil). presentations : { [id de source] = le résultat de C.Presenter }.
function C.InfobulleRangee(rangee, presentations)
	local lignes = {}
	if rangee.statut == "complet" then
		lignes[#lignes + 1] = { "Affiché par " .. rangee.addons .. " addons : tu peux n'en garder qu'un, celui que tu veux.", "orange" }
	elseif rangee.statut == "partiel" then
		lignes[#lignes + 1] = { rangee.addons .. " affichages se recoupent en partie : lis les précisions.", "orange" }
	end
	for _, element in ipairs(rangee.elements) do
		local p = presentations[element.source.id]
		if p then
			lignes[#lignes + 1] = { p.addon .. " : " .. p.etat .. (p.remarque and (" (" .. p.remarque .. ")") or ""), p.ton }
			lignes[#lignes + 1] = { p.detail }
		end
	end
	return rangee.entier, lignes
end
