-- zant, sources d'affichage : qui écrit dans l'infobulle d'un objet, qui dessine sur les icônes.
-- Données pures et fonctions pures (aucun appel au jeu ni à un autre addon) : essayées hors jeu
-- par outils/essais/essai-sources.lua. Tout ce qui touche un autre addon est dans SourcesActions.lua.
-- Chaque entrée a été relue le 22/11/2026 (soir) dans le code installé, après la mise à jour de
-- Keep or Toss (2.4.1) et de GearQuest (1.3.3) : `preuve` donne fichier:ligne de l'addon.
-- Ajoutés le 12/12/2026, lus dans le code installé : Auctionator 359, TradeSkillMaster 4.15.12,
-- AllTheThings 5.5.3, Questweaver 5.14.1, EasyFind 5.12.0 (et son module de notes).
-- Regardés le même jour, rien pour cette page : ClassicBestiary (infobulles de créatures seulement,
-- ClassicBestiary/tooltip.lua:1251-1254), Need (ses propres fenêtres), AtlasLootClassic_BiS et
-- WhatsTraining_RecipeSources (des données, aucune infobulle d'objet).
local _, ns = ...

local S = {}
ns.Sources = S

-- Groupes : ce que l'information FAIT. La page range les lignes par groupe ; deux addons dans le
-- même groupe donnent la même information (doublon), sauf si le groupe est marqué `distinctes`
-- (des informations voisines, rangées ensemble pour la lecture, jamais comptées en double).
S.GROUPES = {
	-- infobulle
	prix = { nom = "Prix" },
	provenance = { nom = "Provenance du butin" },
	classement = { nom = "Classement de l'équipement" },
	comparaison = { nom = "Comparaison avec ce que je porte" },
	quantite = { nom = "Quantité possédée" },
	quete = { nom = "Quêtes et utilité" },
	livre = { nom = "Livres de la bibliothèque" },
	collection = { nom = "Collections" },
	identifiant = { nom = "Numéros techniques" },
	divers = { nom = "Autres informations", distinctes = true },
	-- icônes
	etoile = { nom = "Meilleur objet (étoile)" },
	fleche = { nom = "Amélioration (flèche verte)" },
	tri = { nom = "À garder ou à vendre", distinctes = true },
	ecrit = { nom = "Informations écrites sur l'icône", distinctes = true },
	marques = { nom = "Autres marques", distinctes = true },
}
S.ORDRE_GROUPES = { "prix", "provenance", "classement", "comparaison", "quantite", "quete", "livre", "collection", "identifiant", "divers",
	"etoile", "fleche", "tri", "ecrit", "marques" }

-- Une entrée :
--   id       : notre nom, écrit dans l'historique (ne jamais le changer)
--   addon    : dossier de l'addon, pour C_AddOns.IsAddOnLoaded
--   nom      : nom de l'addon, tel qu'il est affiché sur la ligne
--   court    : ce que c'est, en trois mots (pour /zant sources)
--   clair    : nom de l'information, en langage courant (la ligne de la page)
--   exemple  : ce qu'on voit à l'écran, en quelques mots (affiché en petit sous le nom)
--   attention: ce que cacher la ligne coupe d'autre, s'il y a lieu
--   lieu     : "infobulle", "sac" (icônes des sacs) ou "autre" (autres icônes d'objet)
--   groupe   : le groupe où la ligne est rangée (ce que l'information fait)
--   partiel  : true si elle ne donne qu'une partie de l'information du groupe (jamais un doublon franc)
--   nuance   : ce qui la distingue des autres lignes du groupe, s'il y a lieu
--   aussi    : autres groupes qu'elle recoupe EN PARTIE : liste de { groupe = , nuance = }.
--              La ligne y est répétée (même interrupteur), avec sa nuance.
--   niveau   : "A" fonction publique de l'addon, "B" écriture dans sa table de réglages
--              (relue par l'addon à chaque affichage), "C" aucun moyen propre
--   chemin   : où lire (et, niveau B, écrire) le réglage, depuis les globales
--   cheminPerso : le même réglage dans la table « pour ce personnage seulement » de l'addon. Quand
--              cette table existe, l'addon ne lit plus que celle-là : zant aussi (S.CheminDe).
--   affiche, masque : les deux valeurs du réglage
--   absent   : état quand la clé n'existe pas, seulement si le code de l'addon le prouve
--   variantes: pour un réglage à plus de deux valeurs : { [valeur] = { etat = "affiche" | "masque",
--              mot = ce que l'interrupteur écrit, precision = la phrase ajoutée sous le nom } }.
--              Un clic écrit toujours `affiche` ou `masque` ; la valeur d'avant est notée telle
--              quelle dans l'historique, et l'annulation la remet telle quelle.
--   bascule  : niveau A, chemin de la fonction qui inverse le réglage
--   coin     : identifiant du widget de coin dans Baganator (lu par son API publique)
--   toujours : niveau C, la source n'a aucun réglage : affichée dès que l'addon est chargé
--   ouvrir   : niveau C, { slash = nom dans SlashCmdList, texte = argument }
--   ou       : niveau C, où trouver le réglage dans les options de l'addon
--              (sans `coin` ni `toujours`, zant ne sait pas lire l'état : la ligne dit « Chez lui »)
--   apres    : fonction de l'addon à appeler après un changement, pour redessiner tout de suite
local BAGANATOR_REDESSINE = { chemin = { "Baganator", "API", "RequestItemButtonsRefresh" } }
local COMPANION_REDESSINE = { chemin = { "ForeverCompanion", "RefreshScaleOverlays" }, soi = { "ForeverCompanion" } }
-- Ce que fait la case de GearQuest elle-même après avoir écrit le réglage (Log.lua:15672-15677).
local GEARQUEST_REDESSINE = { chemin = { "GearQuest", "Indicator", "ApplyArrowVisibility" }, soi = { "GearQuest", "Indicator" } }
local BAGANATOR_OPTIONS = { slash = "Baganator", texte = "" }
local BAGANATOR_OU = "dans ses réglages d'icônes"
-- Auctionator : un seul réglage par ligne, lu à chaque infobulle par Auctionator.Config.Get
-- (Auctionator/Source/Config/Main.lua:219-227) : dans AUCTIONATOR_CHARACTER_CONFIG si cette table
-- existe (case « N'appliquer les paramètres que pour ce personnage »,
-- Auctionator/Source/Config/Main.lua:171-185), sinon dans AUCTIONATOR_CONFIG. Sa propre case ne fait
-- qu'écrire (Config.Set, Auctionator/Source/Config/Main.lua:159-168 ;
-- Auctionator/Source_ModernAH/Config/Mixins/Tooltips.lua:37-43) : rien à redessiner. Une clé absente
-- vaut « caché » (nil dans un « if ») ; Auctionator remet ses défauts au chargement
-- (Auctionator/Source/Config/Main.lua:195-217).
-- Laissés chez lui : l'âge du prix (auction_age_tooltips), le prix pour la pile avec Maj, le courrier.
-- « auction_mean_tooltips » (Auctionator/Source/Tooltips/Main.lua:210) n'a pas de case dans ses
-- options sur Forever.
-- AllTheThings : ses réglages sont dans un profil choisi par personnage, parfois changé tout seul
-- (AllTheThingsProfiles.Profiles[...], AllTheThings/src/Settings/Settings.lua:546-568,979-988,1041-1044),
-- et sa case passe par une fonction qui vide un cache et redessine (SetTooltipSetting,
-- AllTheThings/src/Settings/Settings.lua:1559-1566) : pas de table fixe à lire ni à écrire, donc
-- niveau C. « /att settings » ouvre ses réglages (fichier « Settings Window.lua » du dossier
-- src/Settings d'AllTheThings, lignes 501 à 539). La clé de SlashCmdList est fabriquée : « ATT » suivi
-- du premier nom de la commande en majuscules (AllTheThings/src/Commands.lua:356,361,415), soit
-- SlashCmdList.ATTATT ; le nom « ATTATT » n'est donc écrit nulle part dans son code.
local ATT_OPTIONS = { slash = "ATTATT", texte = "settings" }

S.liste = {
	-- Infobulle d'objet ------------------------------------------------------
	{ id = "fc_encheres", addon = "ForeverCompanion", nom = "Forever Companion", court = "prix aux enchères", lieu = "infobulle",
		clair = "Prix à l'hôtel des ventes",
		exemple = "« Auction (19 h) » et le prix à droite",
		groupe = "prix", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "ah_tooltip" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Auction.lua:730 ; Config.lua:13 ; Options.lua:816" },
	{ id = "fc_moyenne", addon = "ForeverCompanion", nom = "Forever Companion", court = "moyenne sur 7 jours", lieu = "infobulle",
		clair = "Prix moyen sur 7 jours",
		exemple = "« 7-day average » et le prix à droite, sous la ligne « Auction »",
		-- En partie seulement : depuis qu'Auctionator est rangé ici, une moyenne ne doit pas être dite
		-- « en double » avec un prix du moment.
		partiel = true, nuance = "une moyenne sur plusieurs jours, pas le prix du moment",
		groupe = "prix", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "ah_tooltip_avg" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Auction.lua:733 ; Config.lua:13 ; Options.lua:817" },
	{ id = "fc_marchand", addon = "ForeverCompanion", nom = "Forever Companion", court = "prix au marchand", lieu = "infobulle",
		clair = "Prix chez le marchand",
		exemple = "« Vendor » et le prix à droite",
		groupe = "prix", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "ah_tooltip_vendor" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Auction.lua:739 ; Config.lua:13 ; Options.lua:818" },
	{ id = "fc_desenchanter", addon = "ForeverCompanion", nom = "Forever Companion", court = "valeur au désenchantement", lieu = "infobulle",
		clair = "Valeur si je le désenchante",
		exemple = "« Disenchant » et un prix approximatif à droite",
		-- Forever Companion 0.7 : le réglage est passé du compte (db.global) au personnage (db.char).
		-- Jamais réglé : la ligne n'apparaît que si le personnage connaît l'Enchantement
		-- (FC:DisenchantTooltipOn, Auction.lua:796-801) ; zant dit « caché », ce qui est vrai pour les autres.
		groupe = "prix", niveau = "B", chemin = { "ForeverCompanion", "db", "char", "ah_tooltip_de" }, affiche = true, masque = false, absent = "masque",
		nuance = "réglage propre à chaque personnage ; sans réglage, un enchanteur la voit quand même",
		preuve = "ForeverCompanion/Auction.lua:796-801 ; Config.lua:18-19 ; Options.lua:833-834" },
	{ id = "atr_encheres", addon = "Auctionator", nom = "Auctionator", court = "prix aux enchères", lieu = "infobulle",
		clair = "Prix à l'hôtel des ventes",
		exemple = "« Enchère » et le prix à droite",
		attention = "cacher enlève aussi ses prix dans la fenêtre de métier",
		groupe = "prix", niveau = "B", chemin = { "AUCTIONATOR_CONFIG", "auction_tooltips" },
		cheminPerso = { "AUCTIONATOR_CHARACTER_CONFIG", "auction_tooltips" }, affiche = true, masque = false, absent = "masque",
		preuve = "Auctionator/Source/Tooltips/Main.lua:190-193,349 ; Source/Config/Main.lua:6,83,219-227 ; Source_ModernAH/Config/Mixins/Tooltips.lua:40" },
	{ id = "atr_marchand", addon = "Auctionator", nom = "Auctionator", court = "prix au marchand", lieu = "infobulle",
		clair = "Prix chez le marchand",
		exemple = "« Vendeur » et le prix à droite",
		groupe = "prix", niveau = "B", chemin = { "AUCTIONATOR_CONFIG", "vendor_tooltips" },
		cheminPerso = { "AUCTIONATOR_CHARACTER_CONFIG", "vendor_tooltips" }, affiche = true, masque = false, absent = "masque",
		preuve = "Auctionator/Source/Tooltips/Main.lua:172-178 ; Source/Config/Main.lua:5,82,219-227 ; Source_ModernAH/Config/Mixins/Tooltips.lua:39" },
	{ id = "atr_desenchanter", addon = "Auctionator", nom = "Auctionator", court = "valeur au désenchantement", lieu = "infobulle",
		clair = "Valeur si je le désenchante",
		exemple = "« Désenchantement » et un prix à droite, sur l'équipement qui se désenchante",
		nuance = "avec Maj tenue, détaille aussi ce que le désenchantement peut donner",
		groupe = "prix", niveau = "B", chemin = { "AUCTIONATOR_CONFIG", "enchant_tooltips" },
		cheminPerso = { "AUCTIONATOR_CHARACTER_CONFIG", "enchant_tooltips" }, affiche = true, masque = false, absent = "masque",
		preuve = "Auctionator/Source/Tooltips/Main.lua:108-115,239-249 ; Source/Config/Main.lua:11,88,219-227 ; Source_ModernAH/Config/Mixins/Tooltips.lua:41" },
	-- TradeSkillMaster : ses réglages d'infobulle sont dans sa base interne (clés « tooltipOptions »
	-- déclarées par TradeSkillMaster/LibTSMSystem/Source/AddonSettings/Schema.lua:239-252, lues par des
	-- « vues », TradeSkillMaster/LibTSMApp/Source/Tooltip/Internal/Config.lua:35-40 et
	-- TradeSkillMaster/LibTSMApp/Source/Tooltip/Internal/TooltipInfo.lua:24-34) : rien de fixe à lire
	-- ni à écrire, donc niveau C. « /tsm » sans argument ouvre ou ferme sa fenêtre
	-- (TradeSkillMaster/LibTSMApp/Source/Service/SlashCommands.lua:28,91 ;
	-- TradeSkillMaster/App/MainUI/Core.lua:65 ; la clé de SlashCmdList est la commande en majuscules,
	-- TradeSkillMaster/LibTSMWoW/Source/UI/SlashCommandList.lua:16-20).
	{ id = "tsm_prix", addon = "TradeSkillMaster", nom = "TradeSkillMaster", court = "prix et valeurs", lieu = "infobulle",
		clair = "Prix et valeurs de TSM",
		exemple = "un bloc « TSM » : prix au marchand, prix de l'hôtel des ventes",
		groupe = "prix",
		aussi = { { groupe = "quantite", nuance = "compte aussi ce que tu possèdes (« Inventaire »)" } },
		niveau = "C", ouvrir = { slash = "TSM", texte = "" }, ou = "sa fenêtre, Réglages",
		preuve = "TradeSkillMaster/LibTSMApp/Source/Tooltip/Internal/Config.lua:83-123 ; LibTSMApp/Source/Tooltip/Internal/AuctionDB.lua:44-48 ; LibTSMApp/Source/Tooltip/Internal/General/Vendor.lua:24-25 ; LibTSMApp/Source/Tooltip/Internal/General/Inventory.lua:52-53,169 ; LibTSMApp/Source/Service/SlashCommands.lua:28,91" },
	{ id = "dj_provenance", addon = "ForeverDungeonJournal", nom = "Dungeon Journal", court = "boss et donjon", lieu = "infobulle",
		clair = "D'où vient l'objet",
		exemple = "une ligne dorée avec un petit livre : le boss ou la quête, puis le donjon",
		groupe = "provenance", niveau = "A", chemin = { "ForeverDungeonJournalDB", "itemSourceStrip" }, affiche = true, masque = false, absent = "affiche",
		bascule = { "ForeverDungeonJournal_NS", "ToggleItemSourceStrip" },
		preuve = "ForeverDungeonJournal/Systems/ItemSource.lua:20,350 ; SettingsPanel.lua:196-197" },
	{ id = "att_provenance", addon = "AllTheThings", nom = "AllTheThings", court = "emplacements des sources", lieu = "infobulle",
		clair = "D'où vient l'objet",
		exemple = "une ligne par endroit : la zone ou le donjon, puis le boss ou le marchand",
		groupe = "provenance", niveau = "C", ouvrir = ATT_OPTIONS, ou = "Interface, Infobulles : « Emplacements des sources »",
		preuve = "AllTheThings/AllTheThings.lua:393-398,510-518 ; src/Settings/Settings.lua:436 ; src/Modules/Tooltip.lua:715-737" },
	{ id = "fc_bis", addon = "ForeverCompanion", nom = "Forever Companion", court = "bloc des meilleurs objets", lieu = "infobulle",
		clair = "Classement pour chaque classe",
		exemple = "le donjon et le boss en gris, puis « Spec name » et une ligne par classe et spécialisation",
		groupe = "classement",
		aussi = { { groupe = "provenance", nuance = "le donjon et le boss sont en tête de son classement ; cacher cette ligne enlève aussi le classement" } },
		niveau = "B", chemin = { "ForeverCompanion", "db", "global", "bis_tooltip" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Tooltip.lua:198 ; Config.lua:34 ; Options.lua:227-229" },
	{ id = "gq_rang", addon = "GearQuestForever", nom = "GearQuest", court = "rang de l'objet", lieu = "infobulle",
		clair = "Classement pour ma spécialisation",
		exemple = "« Rang n°3 pour votre niveau » en jaune, ou « Non classé à votre niveau » en gris",
		groupe = "classement", niveau = "B", chemin = { "GearQuestForeverDB", "settings", "showGearScore" }, affiche = true, masque = false, absent = "affiche",
		preuve = "GearQuestForever/Data.lua:7331 ; écrit par Log.lua:12769 ; relu Log.lua:15486" },
	{ id = "gq_autres_spes", addon = "GearQuestForever", nom = "GearQuest", court = "rang pour les autres spécialisations", lieu = "infobulle",
		clair = "Classement pour mes autres spécialisations",
		exemple = "« Équilibre : non classé pour votre niveau », une ligne par autre spécialisation",
		groupe = "classement", niveau = "B", chemin = { "GearQuestForeverDB", "settings", "showOtherSpecRanks" }, affiche = true, masque = false, absent = "affiche",
		preuve = "GearQuestForever/Data.lua:7339 ; écrit par Log.lua:12821 ; relu Log.lua:15496" },
	{ id = "fc_echelle", addon = "ForeverCompanion", nom = "Forever Companion", court = "valeur selon l'échelle", lieu = "infobulle",
		clair = "Mieux ou moins bien que ce que je porte",
		exemple = "une note comme « Feral DPS: 51.4 » et, à droite, « +12% » en vert ou « -8% » en rouge",
		groupe = "comparaison", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "scale_tooltip" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Scales.lua:518 ; Config.lua:32 ; Options.lua:386" },
	{ id = "fc_inventaire", addon = "ForeverCompanion", nom = "Forever Companion", court = "objets sur mes personnages", lieu = "infobulle",
		clair = "Combien j'en possède",
		exemple = "une ligne par personnage avec le nombre, puis « Total »",
		attention = "cacher arrête aussi le relevé d'inventaire de Forever Companion",
		groupe = "quantite", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "inventory_enabled" }, affiche = true, masque = false,
		preuve = "ForeverCompanion/Inventory.lua:23 ; Config.lua:30 ; Options.lua:565-566,607-610" },
	{ id = "syn_inventaire", addon = "Syndicator", nom = "Syndicator", court = "objets sur mes personnages", lieu = "infobulle",
		clair = "Combien j'en possède",
		exemple = "« Inventaire » et « Total », puis une ligne par personnage (sacs, banque, courrier)",
		groupe = "quantite", niveau = "B", chemin = { "SYNDICATOR_CONFIG", "show_inventory_tooltips" }, affiche = true, masque = false,
		preuve = "Syndicator/Tracking/Initialize.lua:5 ; Core/Config.lua:9,29,107-110" },
	{ id = "kot_utilite", addon = "KeepOrToss", nom = "Keep or Toss", court = "à quoi sert l'objet", lieu = "infobulle",
		clair = "À quoi sert l'objet",
		exemple = "tout en bas : « A une utilité », puis les quêtes, métiers ou livres qui le demandent",
		groupe = "quete", nuance = "en plus des quêtes, dit aussi les métiers qui demandent l'objet",
		aussi = { { groupe = "livre", nuance = "ne parle d'un livre que comme d'une raison de garder l'objet ; ne dit pas s'il est déjà rangé" } },
		-- Keep or Toss 2.5.0 : l'ancienne case (showQuestUse) est devenue un choix à trois valeurs,
		-- « always », « shift » (seulement Maj tenue) ou « off » ; l'ancienne clé est effacée à chaque
		-- chargement (Core.lua:138-141).
		niveau = "B", chemin = { "KeepOrTossDB", "tooltipSection" }, affiche = "always", masque = "off",
		variantes = { shift = { etat = "affiche", mot = "Avec Maj",
			precision = "en ce moment Keep or Toss ne montre ces lignes que quand tu tiens Maj. Un clic les cache ; « Annuler mes changements » remet « avec Maj »" } },
		preuve = "KeepOrToss/Tooltip.lua:694,702,714 ; défaut Core.lua:12 ; ancienne clé Core.lua:138-141 ; Settings.lua:1112-1114" },
	{ id = "questie_quetes", addon = "Questie", nom = "Questie", court = "quêtes liées à l'objet", lieu = "infobulle",
		clair = "Quêtes qui demandent l'objet",
		exemple = "le nom de la quête en couleur et où j'en suis",
		attention = "cacher enlève aussi les lignes de Questie sur les monstres et les objets du monde",
		groupe = "quete", niveau = "B", chemin = { "Questie", "db", "profile", "enableTooltips" }, affiche = true, masque = false,
		preuve = "Questie/Modules/Tooltips/TooltipHandler.lua:19,67 ; Tooltip.lua:584,738 ; Options/QuestieOptionsDefaults.lua:69" },
	-- Questweaver : réglage du compte (QuestweaverDB, Questweaver/Core.lua:993-994,1037), éteint par
	-- défaut (Questweaver/Core.lua:1009,1022-1024), relu à chaque infobulle (Questweaver/Items.lua:399).
	-- Sa case ne fait qu'écrire (Questweaver/Settings.lua:89-90,210-215).
	{ id = "qw_utilite", addon = "Questweaver", nom = "Questweaver", court = "objet de quête à garder ou non", lieu = "infobulle",
		clair = "Objet de quête : à garder ou non",
		exemple = "« Questweaver: keep », « optional » ou « safe to delete », puis la quête concernée",
		groupe = "quete", nuance = "dit aussi quand un objet de quête ne sert plus",
		niveau = "B", chemin = { "QuestweaverDB", "itemTooltipLines" }, affiche = true, masque = false, absent = "masque",
		preuve = "Questweaver/Items.lua:316-330,399 ; Core.lua:993-994,1009,1037 ; Settings.lua:89,210-215" },
	{ id = "fgt_besoin", addon = "ForeverGoalTracker", nom = "Goal Tracker", court = "utile pour un objectif", lieu = "infobulle",
		clair = "Utile pour un de mes objectifs",
		exemple = "« Needed for », puis l'objectif et « 3 more » ou « Collected »",
		groupe = "quete", partiel = true, nuance = "ce sont les objectifs que je suis dans Goal Tracker, pas les quêtes du jeu",
		niveau = "B", chemin = { "ForeverGoalTrackerDB", "settings", "itemNeeds" }, affiche = true, masque = false, absent = "affiche",
		preuve = "ForeverGoalTracker/ItemTooltips.lua:94 ; Core.lua:280,290-295" },
	{ id = "livres", addon = "Books_on_map_Forever", nom = "Books on Map", court = "livre de la bibliothèque", lieu = "infobulle",
		clair = "Livre déjà rangé à la bibliothèque ou non",
		exemple = "sur un livre : « Library book - collected » ou « missing »",
		groupe = "livre", niveau = "C", toujours = true,
		preuve = "Books_on_map_Forever/Core/Detection.lua:75-92" },
	-- AllTheThings : l'interrupteur général (« Enabled », AllTheThings/src/Modules/Tooltip.lua:783) et
	-- trois familles. Le reste (dizaines de cases des pages Infobulles et Informations) se règle chez lui.
	{ id = "att_tout", addon = "AllTheThings", nom = "AllTheThings", court = "tout son bloc", lieu = "infobulle",
		clair = "Toutes les lignes d'AllTheThings",
		exemple = "tout ce qu'il ajoute d'un coup : collection, provenance, personnages, numéros",
		groupe = "collection", niveau = "C", ouvrir = ATT_OPTIONS, ou = "Interface, Infobulles : « Intégrations des infobulles »",
		preuve = "AllTheThings/src/Modules/Tooltip.lua:783,1367,1601 ; src/Settings/Settings.lua:389,1528-1540" },
	{ id = "att_progression", addon = "AllTheThings", nom = "AllTheThings", court = "état de collection", lieu = "infobulle",
		clair = "Déjà dans ma collection ou non",
		exemple = "à droite du nom de l'objet : acquis ou non, ou un compte",
		groupe = "collection", niveau = "C", ouvrir = ATT_OPTIONS, ou = "Interface, Infobulles : « Progression de la collecte »",
		preuve = "AllTheThings/src/Modules/Tooltip.lua:739-758 ; src/Settings/Settings.lua:422" },
	{ id = "att_connu", addon = "AllTheThings", nom = "AllTheThings", court = "personnages qui l'ont", lieu = "infobulle",
		clair = "Personnages qui l'ont déjà",
		exemple = "« Connu par », puis les noms de tes personnages",
		groupe = "collection", niveau = "C", ouvrir = ATT_OPTIONS, ou = "Interface, Infobulles : « Connu par »",
		preuve = "AllTheThings/src/Settings/Settings.lua:396 ; db/Camelot/Locales/frFR.lua:663-664" },
	{ id = "questie_id", addon = "Questie", nom = "Questie", court = "numéro d'objet", lieu = "infobulle",
		clair = "Numéro de l'objet",
		exemple = "« Item ID » et un numéro (seulement si les quêtes de Questie sont affichées)",
		groupe = "identifiant", niveau = "B", chemin = { "Questie", "db", "profile", "enableTooltipsItemID" }, affiche = true, masque = false,
		preuve = "Questie/Modules/Tooltips/TooltipHandler.lua:87 ; Options/QuestieOptionsDefaults.lua:70" },
	{ id = "gb_id", addon = "GlowingBars", nom = "Glowing Bars", court = "numéros d'objet et de sort", lieu = "infobulle",
		clair = "Numéros de l'objet et du sort",
		exemple = "« Item ID: 1234 » et « Use spell ID: 5678 »",
		groupe = "identifiant", niveau = "C", ouvrir = { slash = "GLOWINGBARS", texte = "settings" },
		ou = "onglet General, case « Show spell and item IDs in tooltips »",
		preuve = "GlowingBars/GlowingBars.lua:11613-11617,21329,23826-23831 (non relu le soir du 22/11)" },
	{ id = "al_infos", addon = "AtlasLootClassic", nom = "AtlasLoot", court = "numéro et niveau d'objet", lieu = "infobulle",
		clair = "Niveau et numéro de l'objet",
		exemple = "« Item level: », et « ItemID: » si AtlasLoot est réglé pour le montrer",
		groupe = "identifiant", niveau = "B", chemin = { "AtlasLoot", "db", "showTooltipInfoGlobal" }, affiche = true, masque = false,
		preuve = "AtlasLootClassic/Core/Tooltip.lua:126,145-153 ; db.lua:4-6 ; AtlasLoot.lua:65,76" },
	{ id = "att_id", addon = "AllTheThings", nom = "AllTheThings", court = "numéro d'objet", lieu = "infobulle",
		clair = "Numéro de l'objet",
		exemple = "« ID d'objet » et un numéro",
		groupe = "identifiant", niveau = "C", ouvrir = ATT_OPTIONS, ou = "Interface, Informations : « ID d'objet »",
		preuve = "AllTheThings/src/Settings/Settings.lua:503 ; db/Camelot/Locales/frFR.lua:635" },
	{ id = "gq_enchantement", addon = "GearQuestForever", nom = "GearQuest", court = "enchantement conseillé", lieu = "infobulle",
		clair = "Enchantement conseillé",
		exemple = "« Recommended enchantment: » et le nom de l'enchantement",
		groupe = "divers", niveau = "B", chemin = { "GearQuestForeverDB", "settings", "showGearEnchant" }, affiche = true, masque = false, absent = "masque",
		preuve = "GearQuestForever/Enchant.lua:316 ; écrit par Log.lua:13079 ; relu Log.lua:13100" },
	{ id = "wt_grimoires", addon = "WhatsTraining", nom = "What's Training", court = "grimoires de démon", lieu = "infobulle",
		clair = "Grimoire de démon déjà appris ou non",
		exemple = "chez un marchand, sur les grimoires de démoniste : une ligne rouge ou jaune",
		groupe = "divers", niveau = "C", toujours = true,
		preuve = "WhatsTraining/Classes/WarlockTomes.lua:335-352" },
	-- EasyFind : réglages du compte, dans EasyFindDB (EasyFind.db = EasyFindDB,
	-- EasyFind/Core/Main.lua:825,840), relus à chaque infobulle ; absents ou vrais = affiché
	-- (« ~= false »). Ses cases écrivent puis rafraîchissent seulement sa fenêtre de notes
	-- (EasyFind/Core/Extensions.lua:37-50).
	{ id = "ef_notes", addon = "EasyFind_Notes", nom = "EasyFind Notes", court = "mes notes", lieu = "infobulle",
		clair = "Mes notes sur l'objet",
		exemple = "« Note : » puis le texte d'une note que tu as accrochée à cet objet",
		attention = "cacher enlève aussi tes notes des infobulles de créatures, de joueurs et de sorts",
		-- La note « d'objet » ancienne manière (ItemNoteLine) n'est pas soumise à ce réglage.
		nuance = "une note écrite directement sur l'objet peut rester affichée",
		groupe = "divers", niveau = "B", chemin = { "EasyFindDB", "notesTooltips" }, affiche = true, masque = false, absent = "affiche",
		preuve = "EasyFind_Notes/Notes.lua:8137-8141,8172,8233-8240,8267 ; EasyFind/Core/Main.lua:825,840 ; EasyFind/Core/Extensions.lua:42-50,194" },
	-- Affiché seulement sur les objets des sacs, de la banque et de la fiche de personnage
	-- (EasyFind/Search/NoteMenus.lua:227-247), et si le clic pour les notes n'est pas coupé chez
	-- EasyFind (notesPlayerMenu, notesClick : EasyFind/Search/NoteMenus.lua:244,248-249).
	{ id = "ef_indice", addon = "EasyFind", nom = "EasyFind", court = "rappel du clic pour une note", lieu = "infobulle",
		clair = "Rappel du clic pour créer une note",
		exemple = "en vert, sur les objets de tes sacs : « <… pour créer une note> »",
		groupe = "divers", niveau = "B", chemin = { "EasyFindDB", "notesClickHint" }, affiche = true, masque = false, absent = "affiche",
		preuve = "EasyFind/Search/NoteMenus.lua:242-259 ; Locales/frFR.lua:1286-1287 ; Core/Main.lua:825,840 ; Core/Extensions.lua:42-50,197" },

	-- Icônes des sacs --------------------------------------------------------
	{ id = "fc_etoile", addon = "ForeverCompanion", nom = "Forever Companion", court = "étoile des meilleurs objets", lieu = "sac",
		clair = "Étoile des meilleurs objets",
		exemple = "une étoile dorée sur le meilleur objet, terne sur les suivants",
		groupe = "etoile", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "scale_stars" }, affiche = true, masque = false,
		coin = "forevercompanion_bis", apres = COMPANION_REDESSINE,
		preuve = "ForeverCompanion/ScalesOverlay.lua:49,317 ; Config.lua:32 ; Options.lua:390" },
	{ id = "fc_fleche", addon = "ForeverCompanion", nom = "Forever Companion", court = "flèche d'amélioration", lieu = "sac",
		clair = "Flèche verte : mieux que ce que je porte",
		exemple = "une flèche verte sur l'icône, dans les sacs",
		groupe = "fleche", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "scale_arrows" }, affiche = true, masque = false,
		coin = "forevercompanion_upgrade", apres = COMPANION_REDESSINE,
		preuve = "ForeverCompanion/ScalesOverlay.lua:44,304 ; Config.lua:32 ; Options.lua:388" },
	{ id = "gq_fleche", addon = "GearQuestForever", nom = "GearQuest", court = "flèche d'amélioration", lieu = "autre",
		clair = "Flèche verte sur les récompenses et le butin",
		exemple = "une flèche verte sur les récompenses de quête, le butin et chez le marchand (pas dans les sacs)",
		groupe = "fleche", partiel = true, nuance = "pas dans les sacs ; ne fait double emploi avec Forever Companion que chez le marchand et sur le butin",
		-- Réglage inversé : la clé dit « cacher ». false ou absente = affiché.
		niveau = "B", chemin = { "GearQuestForeverDB", "settings", "hideUpgradeArrows" }, affiche = false, masque = true, absent = "affiche",
		apres = GEARQUEST_REDESSINE,
		preuve = "GearQuestForever/Indicator.lua:877-885,899-909,916 ; écrit par Log.lua:14388 ; relu Log.lua:15665 ; Core.lua:11" },
	{ id = "bag_dechet", addon = "Baganator", nom = "Baganator", court = "pièce sur les déchets", lieu = "sac",
		clair = "Pièce sur les objets à vendre",
		exemple = "une petite pièce sur les objets gris, bons à vendre",
		groupe = "tri", niveau = "C", coin = "junk", ouvrir = BAGANATOR_OPTIONS, ou = BAGANATOR_OU,
		preuve = "Baganator/API/ItemButton.lua:283 ; API/Main.lua:244 ; Core/SlashCmd.lua:6,141" },
	{ id = "kot_marques", addon = "KeepOrToss", nom = "Keep or Toss", court = "marque de coin", lieu = "sac",
		clair = "Marque « à garder »",
		exemple = "une petite marque dans un coin de l'icône, selon la raison de garder l'objet",
		groupe = "tri", niveau = "B", chemin = { "KeepOrTossDB", "bagMarks" }, affiche = true, masque = false,
		coin = "keeportoss", apres = BAGANATOR_REDESSINE,
		preuve = "KeepOrToss/BagMarks.lua:112,149 ; Core.lua:15 ; Settings.lua:935-936" },
	{ id = "bag_niveau", addon = "Baganator", nom = "Baganator", court = "niveau d'objet", lieu = "sac",
		clair = "Niveau d'objet sur l'équipement",
		exemple = "un nombre sur les armes et les armures",
		groupe = "ecrit", niveau = "C", coin = "item_level", ouvrir = BAGANATOR_OPTIONS, ou = BAGANATOR_OU,
		preuve = "Baganator/API/ItemButton.lua:64 ; API/Main.lua:244" },
	{ id = "bag_ensemble", addon = "Baganator", nom = "Baganator", court = "ensemble d'équipement", lieu = "sac",
		clair = "Marque des ensembles d'équipement",
		exemple = "une marque sur les objets rangés dans un ensemble d'équipement",
		groupe = "ecrit", niveau = "C", coin = "equipment_set", ouvrir = BAGANATOR_OPTIONS, ou = BAGANATOR_OU,
		preuve = "Baganator/API/ItemButton.lua:307 ; API/Main.lua:244" },
	{ id = "bag_quantite", addon = "Baganator", nom = "Baganator", court = "nombre dans la pile", lieu = "sac",
		clair = "Nombre d'objets dans la pile",
		exemple = "le nombre écrit sur l'icône",
		groupe = "ecrit", niveau = "C", coin = "quantity", ouvrir = BAGANATOR_OPTIONS, ou = BAGANATOR_OU,
		preuve = "Baganator/API/ItemButton.lua:276 ; API/Main.lua:244" },
	{ id = "kot_contour", addon = "KeepOrToss", nom = "Keep or Toss", court = "contour des objets nouveaux", lieu = "sac",
		clair = "Contour des objets nouveaux dans Forever",
		exemple = "un cadre de couleur autour de l'icône (sacs, banque, marchand, butin)",
		groupe = "marques", niveau = "B", chemin = { "KeepOrTossDB", "newOutline" }, affiche = true, masque = false,
		apres = BAGANATOR_REDESSINE,
		preuve = "KeepOrToss/BagMarks.lua:45 ; Theme.lua:404 ; Core.lua:13 ; Settings.lua:924-925" },
	{ id = "fc_partout", addon = "ForeverCompanion", nom = "Forever Companion", court = "étoile et flèche hors Baganator", lieu = "sac",
		clair = "Étoile et flèche aussi hors des sacs",
		exemple = "les mêmes marques à la banque, chez le marchand et sur le butin",
		groupe = "marques", niveau = "B", chemin = { "ForeverCompanion", "db", "global", "scale_badges_more" }, affiche = true, masque = false,
		apres = COMPANION_REDESSINE,
		preuve = "ForeverCompanion/ScalesOverlay.lua:133 ; Options.lua:392 ; Config.lua:32" },
}
-- Retirée le 22/11/2026 : « kot_nouveau » (KeepOrTossDB.tintNew). Keep or Toss 2.4.1 efface cette clé
-- à chaque chargement et ne la lit plus (Core.lua:150-153) : seul le contour marque les objets nouveaux.

---------------------------------------------------------------------------
-- Lecture d'état (pure : la racine est donnée par l'appelant)
---------------------------------------------------------------------------

-- Suit `chemin` depuis `racine`, sur `nombre` maillons (tous par défaut).
-- Renvoie la valeur trouvée, puis false si un maillon n'est pas une table.
function S.Suivre(racine, chemin, nombre)
	local noeud = racine
	for i = 1, nombre or #chemin do
		if type(noeud) ~= "table" then return nil, false end
		noeud = noeud[chemin[i]]
	end
	return noeud, true
end

-- La variante que désigne une valeur de réglage (voir `variantes`), ou nil.
function S.Variante(source, valeur)
	if valeur == nil or type(source.variantes) ~= "table" then return nil end
	local variante = source.variantes[valeur]
	if type(variante) ~= "table" then return nil end
	return variante
end

-- L'état que donne une valeur de réglage : "affiche", "masque" ou "inconnu".
function S.EtatDeValeur(source, valeur)
	if valeur == nil then return source.absent or "inconnu" end
	if valeur == source.masque then return "masque" end
	if valeur == source.affiche then return "affiche" end
	local variante = S.Variante(source, valeur)
	if variante then return variante.etat end
	return "inconnu"
end

-- La valeur à écrire pour amener une source (niveau B) à l'état voulu. Écrit en toutes lettres :
-- « voulu == "affiche" and source.affiche or source.masque » donne la mauvaise valeur dès que
-- `affiche` vaut false (réglage inversé, comme « hideUpgradeArrows »).
function S.ValeurPour(source, voulu)
	if voulu == "affiche" then return source.affiche end
	return source.masque
end

-- Le chemin en service pour une source : `cheminPerso` quand la table qu'il désigne existe
-- (l'addon ne lit alors plus que ses réglages « pour ce personnage seulement »), sinon `chemin`.
-- Renvoie le chemin, puis true si c'est celui du personnage.
function S.CheminDe(source, racine)
	local perso = source.cheminPerso
	if perso then
		local parent, trouve = S.Suivre(racine, perso, #perso - 1)
		if trouve and type(parent) == "table" then return perso, true end
	end
	return source.chemin, false
end

-- État d'une source : "non_charge", "affiche", "masque" ou "inconnu" ; puis la valeur brute lue,
-- puis true si elle vient des réglages « pour ce personnage seulement ».
function S.Etat(source, racine, charge)
	if not charge then return "non_charge" end
	if source.toujours then return "affiche" end
	if not source.chemin then return "inconnu" end
	local chemin, perso = S.CheminDe(source, racine)
	local valeur, trouve = S.Suivre(racine, chemin)
	if not trouve then return "inconnu" end
	return S.EtatDeValeur(source, valeur), valeur, perso
end

function S.ParId(id)
	for _, source in ipairs(S.liste) do
		if source.id == id then return source end
	end
	return nil
end

---------------------------------------------------------------------------
-- Pour la page et la commande
---------------------------------------------------------------------------

-- Les sources d'un onglet : "infobulle", ou "sac" (icônes des sacs et autres icônes).
function S.DeLOnglet(onglet)
	local sources = {}
	for _, source in ipairs(S.liste) do
		if (source.lieu == "infobulle") == (onglet == "infobulle") then sources[#sources + 1] = source end
	end
	return sources
end

-- Les membres d'un groupe, dans l'ordre de la table : liste de { source, partiel, nuance }.
-- `onglet` facultatif : seulement les sources de cet onglet.
function S.Membres(groupe, onglet)
	local membres = {}
	local sources = onglet and S.DeLOnglet(onglet) or S.liste
	for _, source in ipairs(sources) do
		if source.groupe == groupe then
			membres[#membres + 1] = { source = source, partiel = source.partiel == true, nuance = source.nuance }
		end
		for _, autre in ipairs(source.aussi or {}) do
			if autre.groupe == groupe then
				membres[#membres + 1] = { source = source, partiel = true, nuance = autre.nuance }
			end
		end
	end
	return membres
end

-- Y a-t-il double emploi dans ce groupe, parmi ce qui est affiché en ce moment ?
-- Renvoie "complet" (au moins deux addons donnent franchement la même information), "partiel"
-- (deux addons se recoupent en partie) ou nil ; puis le nombre d'addons concernés.
-- etats : { [id] = état }.
function S.Statut(groupe, membres, etats)
	if S.GROUPES[groupe].distinctes then return nil, 0 end
	local francs, tous, nombreFrancs, nombreTous = {}, {}, 0, 0
	for _, membre in ipairs(membres) do
		local addon = membre.source.addon
		if etats[membre.source.id] == "affiche" then
			if not tous[addon] then
				tous[addon] = true
				nombreTous = nombreTous + 1
			end
			if not membre.partiel and not francs[addon] then
				francs[addon] = true
				nombreFrancs = nombreFrancs + 1
			end
		end
	end
	if nombreFrancs >= 2 then return "complet", nombreFrancs end
	if nombreTous >= 2 then return "partiel", nombreTous end
	return nil, nombreTous
end

-- Ce que la page montre pour un onglet, regroupé par fonction, dans l'ordre des groupes :
--   { sorte = "titre", groupe, nom, statut, addons, replie }
--   { sorte = "ligne", source, groupe, partiel, nuance, statut }   (une par addon qui donne l'information)
--   { sorte = "note", texte }                                       (à la fin : les addons non chargés)
-- Une source dont l'addon n'est pas chargé n'a pas de ligne : il n'y a rien à régler chez lui.
-- replis (facultatif) : { [groupe] = true } pour un groupe replié ; il garde son titre (et son
-- double emploi éventuel), ses lignes ne sont pas rendues.
function S.Elements(onglet, etats, replis)
	local elements = {}
	replis = replis or {}
	local function charge(source)
		return etats[source.id] ~= nil and etats[source.id] ~= "non_charge"
	end
	for _, groupe in ipairs(S.ORDRE_GROUPES) do
		local presents = {}
		for _, membre in ipairs(S.Membres(groupe, onglet)) do
			if charge(membre.source) then presents[#presents + 1] = membre end
		end
		if #presents > 0 then
			local statut, addons = S.Statut(groupe, presents, etats)
			local replie = replis[groupe] == true
			elements[#elements + 1] = { sorte = "titre", groupe = groupe, nom = S.GROUPES[groupe].nom, statut = statut, addons = addons, replie = replie }
			if not replie then
				for _, membre in ipairs(presents) do
					elements[#elements + 1] = { sorte = "ligne", source = membre.source, groupe = groupe,
						partiel = membre.partiel, nuance = membre.nuance, statut = statut }
				end
			end
		end
	end
	local absents, vus = {}, {}
	for _, source in ipairs(S.DeLOnglet(onglet)) do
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
function S.TitreGroupe(element)
	if element.statut == "complet" then
		return element.nom .. "  |cffffaa00affiché par " .. element.addons .. " addons : tu peux n'en garder qu'un, celui que tu veux|r"
	elseif element.statut == "partiel" then
		return element.nom .. "  |cffffaa00" .. element.addons .. " addons se recoupent en partie (voir les précisions)|r"
	end
	return element.nom
end

-- Où poser chaque élément dans la zone défilante : liste des décalages depuis le haut (un par
-- élément), puis la hauteur totale du contenu.
function S.Disposer(elements, hauteurTitre, hauteurLigne, hauteurNote)
	local positions, y = {}, 0
	for i, element in ipairs(elements) do
		positions[i] = y
		if element.sorte == "titre" then
			y = y + hauteurTitre
		elseif element.sorte == "ligne" then
			y = y + hauteurLigne
		else
			y = y + hauteurNote
		end
	end
	return positions, y
end

-- Borne une position de défilement : entre 0 et ce qui dépasse de la vue.
-- Renvoie la position bornée, puis la position maximale (0 : tout tient, pas de barre).
function S.Borner(position, hauteurContenu, hauteurVue)
	local maximum = math.max(0, hauteurContenu - hauteurVue)
	if type(position) ~= "number" or position ~= position then position = 0 end
	return math.min(math.max(position, 0), maximum), maximum
end

-- Ce qu'une ligne de la page affiche. Pure : tout est donné par l'appelant.
--   controle : "interrupteur" (un clic change le réglage), "options" (un bouton ouvre les
--              options de l'addon) ou "aucun" ; pret : le contrôle est utilisable
--   element  : la ligne de S.Elements (groupe, partiel, nuance, statut), facultatif
--   remarque : précision sur l'état, facultative
--   variante : la variante que désigne la valeur lue (S.Variante), facultative : son mot remplace
--              « Affiché » ou « Caché », sa précision s'ajoute sous le nom
-- Renvoie { addon, nom, detail, etat, ton, grise } ; ton : "vert", "gris" ou "orange".
function S.Presenter(source, etat, controle, pret, element, remarque, variante)
	local p = { addon = source.nom, nom = source.clair, detail = "On voit : " .. source.exemple .. "." }
	if etat == "affiche" then
		p.etat, p.ton = "Affiché", "vert"
	elseif etat == "masque" then
		p.etat, p.ton = "Caché", "gris"
	else
		p.etat, p.ton = "Introuvable", "orange"
	end
	if variante and variante.etat == etat then
		p.etat = variante.mot
		p.detail = p.detail .. " |cffffd070Précision : " .. variante.precision .. ".|r"
	end
	if element and element.nuance then
		p.detail = p.detail .. " |cffffd070Précision : " .. element.nuance .. ".|r"
	end
	if controle == "interrupteur" and pret then
		if etat == "affiche" and element and element.statut == "complet" and not element.partiel then
			p.nom = p.nom .. "  |cffffaa00en double|r"
		end
		if remarque then p.nom = p.nom .. "  |cffffaa00(" .. remarque .. ")|r" end
		if source.attention then p.detail = p.detail .. " |cffff9060Attention : " .. source.attention .. ".|r" end
		return p
	end
	-- Lignes que zant ne peut pas régler : grisées, avec l'endroit où ça se règle.
	p.grise = true
	if source.toujours then
		p.etat, p.ton = "Toujours affiché", "gris"
		p.detail = p.detail .. " Pas de réglage : la ligne ne part que si tu désactives " .. source.nom .. "."
	elseif controle == "options" then
		if etat ~= "affiche" and etat ~= "masque" then
			-- « ? » : zant aurait dû pouvoir lire l'état (coin de Baganator) et n'y arrive pas.
			-- « Chez lui » : rien à lire, l'addon garde ce réglage pour lui.
			p.etat, p.ton = source.coin and "?" or "Chez lui", "gris"
		end
		p.detail = p.detail .. " Se règle dans les options de " .. source.nom .. (source.ou and (" (" .. source.ou .. ")") or "") .. "."
	else
		p.detail = "zant ne trouve pas ce réglage : il se règle dans les options de " .. source.nom .. "."
	end
	return p
end

---------------------------------------------------------------------------
-- Aperçu : « un peu de tout ». Un objet par famille, pour voir chaque sorte de ligne ajoutée.
---------------------------------------------------------------------------

-- Les familles d'objets de l'aperçu, et ce que chacune sert à montrer (une phrase simple).
S.FAMILLES = {
	equipement = { nom = "Pièce d'équipement", montre = "le classement, la comparaison avec ce que tu portes et d'où vient l'objet" },
	quete = { nom = "Objet de quête", montre = "les quêtes qui le demandent" },
	metier = { nom = "Composant de métier", montre = "le prix à l'hôtel des ventes, combien tu en possèdes et à quoi il sert" },
	consommable = { nom = "Consommable", montre = "les prix et combien tu en possèdes" },
	gris = { nom = "Objet gris", montre = "le prix chez le marchand" },
	livre = { nom = "Livre de la bibliothèque", montre = "s'il est déjà rangé à la bibliothèque ou non" },
	divers = { nom = "Autre objet" },
}
-- L'ordre des icônes de l'aperçu. « divers » n'y est pas : il ne sert qu'à compléter.
S.ORDRE_FAMILLES = { "equipement", "quete", "metier", "consommable", "gris", "livre" }

-- Les livres de la bibliothèque (premier lot) : Books_on_map_Forever/Data/Books.lua:19-36,
-- recoupés par KeepOrToss/Data/QuestLinks.lua:19-34. Aucune classe d'objet ne les distingue.
S.LIVRES = {
	[203754] = true, [203755] = true, [207972] = true, [208185] = true, [208800] = true, [208860] = true,
	[209843] = true, [209844] = true, [209845] = true, [209846] = true, [209847] = true, [209848] = true,
	[209849] = true, [209850] = true, [209851] = true, [210177] = true,
}

-- Objets d'exemple connus, pour les familles que le personnage n'a ni dans ses sacs ni sur lui.
-- Chaque numéro est écrit dans le code d'un addon installé (`preuve`) ; la page vérifie en plus,
-- en jeu, que l'objet existe avant de le proposer.
S.EXEMPLES_CONNUS = {
	{ id = 7230, famille = "equipement", preuve = "ForeverCompanion/Data/Loot.lua:256 ; AtlasLootClassic_DungeonsAndRaids/data.lua:598" },
	{ id = 7667, famille = "quete", preuve = "KeepOrToss/Data/QuestLinks.lua:11" },
	{ id = 2589, famille = "metier", preuve = "ForeverCompanion/Data/Professions.lua:2962" },
	{ id = 118, famille = "consommable", preuve = "ForeverCompanion/Data/Professions.lua:2868" },
	{ id = 2650, famille = "gris", preuve = "ForeverCompanion/Data/Professions.lua:2970 (r=0)" },
	{ id = 203755, famille = "livre", preuve = "Books_on_map_Forever/Data/Books.lua:19" },
}

-- La famille d'un objet. objet : { id, classe, qualite } ; classes : les numéros du jeu, donnés
-- par l'appelant (Enum.ItemClass et Enum.ItemQuality.Poor) :
--   { arme, armure, quete, metier, composant, consommable, gris }
-- Sans classe connue : « divers ». Un objet gris est « gris », même si c'est une arme.
function S.FamilleDe(objet, classes)
	classes = classes or {}
	if S.LIVRES[objet.id] then return "livre" end
	if objet.qualite ~= nil and objet.qualite == classes.gris then return "gris" end
	local classe = objet.classe
	if classe == nil then return "divers" end
	if classe == classes.arme or classe == classes.armure then return "equipement" end
	if classe == classes.quete then return "quete" end
	if classe == classes.metier or classe == classes.composant then return "metier" end
	if classe == classes.consommable then return "consommable" end
	return "divers"
end

local RANG_ORIGINE = { sac = 1, porte = 2, exemple = 3 }

-- Les objets de l'aperçu : au plus `maximum`, tous différents.
-- D'abord un objet par famille, dans l'ordre de S.ORDRE_FAMILLES : celui des sacs s'il y en a un,
-- sinon celui qui est porté, sinon l'objet d'exemple ; à origine égale, le plus rare (son
-- infobulle est la plus chargée). Puis, s'il reste de la place, les autres objets des sacs ou
-- portés, les plus rares d'abord (jamais un objet d'exemple en plus).
-- candidats : liste de { id, icone, qualite, famille, origine = "sac" | "porte" | "exemple", ... },
-- dans l'ordre sacs, équipement, exemples. Un candidat sans famille compte comme « divers ».
function S.Exemples(candidats, maximum)
	local uniques, vus = {}, {}
	for rang, objet in ipairs(candidats) do
		if type(objet.id) == "number" and not vus[objet.id] then
			vus[objet.id] = true
			uniques[#uniques + 1] = { objet = objet, rang = rang, famille = S.FAMILLES[objet.famille] and objet.famille or "divers",
				origine = RANG_ORIGINE[objet.origine] or RANG_ORIGINE.sac, qualite = type(objet.qualite) == "number" and objet.qualite or 0 }
		end
	end
	local function plusRare(a, b)
		if a.qualite ~= b.qualite then return a.qualite > b.qualite end
		return a.rang < b.rang
	end
	local choisis, pris = {}, {}
	for _, famille in ipairs(S.ORDRE_FAMILLES) do
		local meilleur
		for _, u in ipairs(uniques) do
			if u.famille == famille and (not meilleur or u.origine < meilleur.origine or (u.origine == meilleur.origine and plusRare(u, meilleur))) then
				meilleur = u
			end
		end
		if meilleur and #choisis < maximum then
			pris[meilleur] = true
			choisis[#choisis + 1] = meilleur.objet
		end
	end
	local restants = {}
	for _, u in ipairs(uniques) do
		if not pris[u] and u.origine ~= RANG_ORIGINE.exemple then restants[#restants + 1] = u end
	end
	table.sort(restants, plusRare)
	for _, u in ipairs(restants) do
		if #choisis >= maximum then break end
		choisis[#choisis + 1] = u.objet
	end
	return choisis
end

local ORIGINES = {
	sac = "Il est dans tes sacs.",
	porte = "Tu le portes en ce moment.",
	exemple = "C'est un objet d'exemple : tu ne l'as pas sur toi.",
}

-- La phrase écrite sous les icônes de l'aperçu : ce que l'objet choisi sert à montrer.
function S.Legende(objet)
	local famille = S.FAMILLES[objet.famille] or S.FAMILLES.divers
	local texte = famille.nom
	if famille.montre then texte = texte .. " : pour voir " .. famille.montre end
	return texte .. ". " .. (ORIGINES[objet.origine] or ORIGINES.sac)
end

local function etiquette(membre)
	local texte = membre.source.nom .. " (" .. membre.source.court .. ")"
	if membre.partiel then texte = texte .. " [en partie]" end
	return texte
end

-- Les lignes de `/zant sources` : ce qui est affiché en ce moment, rangé par fonction.
function S.Resume(etats)
	local lignes, inconnues, affichees = {}, 0, 0
	for _, source in ipairs(S.liste) do
		if etats[source.id] == "affiche" then affichees = affichees + 1 end
		-- Pas comptées : les lignes que l'addon garde pour lui (niveau C sans coin), illisibles par nature.
		if etats[source.id] == "inconnu" and (source.niveau ~= "C" or source.coin) then inconnues = inconnues + 1 end
	end
	if affichees == 0 then
		lignes[1] = "sources : rien d'affiché en ce moment (addons non chargés ou tout est masqué)."
	else
		lignes[1] = "sources affichées en ce moment : " .. affichees .. "."
	end
	for _, groupe in ipairs(S.ORDRE_GROUPES) do
		local affiches, noms = {}, {}
		for _, membre in ipairs(S.Membres(groupe)) do
			if etats[membre.source.id] == "affiche" then
				affiches[#affiches + 1] = membre
				noms[#noms + 1] = etiquette(membre)
			end
		end
		if #affiches > 0 then
			local statut = S.Statut(groupe, affiches, etats)
			local titre = S.GROUPES[groupe].nom
			if statut == "complet" then
				titre = "|cffffaa00DOUBLON|r " .. titre
			elseif statut == "partiel" then
				titre = "|cffffaa00recoupement partiel|r " .. titre
			end
			lignes[#lignes + 1] = "  " .. titre .. " : " .. table.concat(noms, ", ")
		end
	end
	if inconnues > 0 then lignes[#lignes + 1] = "  état inconnu : " .. inconnues .. " source(s) (voir la page « Infobulles et sacs »)." end
	return lignes
end
