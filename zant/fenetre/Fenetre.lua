-- zant, la fenêtre : un cadre, une barre latérale (portrait du personnage, pages rangées par
-- groupes, une icône par page), une zone de contenu sur un fond illustré.
-- Elle ne connaît aucune page en dur : les modules les déclarent avec ns.Page.
-- Règle : aucun bouton sécurisé ici, sinon la fenêtre ne s'ouvrirait plus en combat.
--
-- Ce fichier porte aussi `ns.Style`, les aides d'apparence partagées par les pages (icônes,
-- barres, titres, or avec pièces, interrupteur et sélecteur communs). Tout ce qui n'est que décor est facultatif : une fonction du
-- jeu absente ou un atlas inconnu donne un repli uni, jamais une erreur.
local _, ns = ...

local LARGEUR, HAUTEUR = 1280, 800
local LARGEUR_BARRE = 216
-- Marges de la zone de contenu (copiées par modules/BranchementsFiches.lua, F.MARGES).
local MARGES = { gauche = 16, haut = 34, droite = 14, bas = 14 }
local HAUTEUR_ENTETE = 70 -- portrait et identité, en haut de la barre latérale

---------------------------------------------------------------------------
-- Style : aides d'apparence
---------------------------------------------------------------------------
local S = {}
ns.Style = S

-- Fichiers d'icônes : chacun est cité dans le code Blizzard de ce client (voir docs).
local ICONES = "Interface\\Icons\\"
S.ICONE_DEFAUT = ICONES .. "INV_Misc_QuestionMark"            -- Blizzard_AddOnList/AddonList.lua:394
S.SURBRILLANCE = "Interface\\QuestFrame\\UI-QuestTitleHighlight" -- Blizzard_FriendsFrame/Camelot/FriendsFrame.xml:381
S.TEXTURE_BARRE = "Interface\\TargetingFrame\\UI-StatusBar"    -- Blizzard_FrameXMLBase/GradualAnimatedStatusBar.xml:62

-- Couleurs maison (r, v, b) : l'or des titres du jeu, et les états.
S.OR = { 1, 0.82, 0 }
S.VERT = { 0.25, 0.85, 0.25 }
S.ORANGE = { 1, 0.6, 0.1 }
S.ROUGE = { 0.9, 0.2, 0.2 }
S.BLEU = { 0.3, 0.55, 1 }
S.GRIS = { 0.6, 0.6, 0.6 }

local function secret(valeur)
	return type(issecretvalue) == "function" and issecretvalue(valeur)
end

-- Une valeur secrète ne se compare pas et ne se calcule pas : on la traite comme absente.
function S.Nombre(valeur)
	if secret(valeur) or type(valeur) ~= "number" then return nil end
	return valeur
end

function S.Texte(valeur)
	if secret(valeur) or type(valeur) ~= "string" or valeur == "" then return nil end
	return valeur
end

-- Appelle une fonction du jeu par son nom si elle existe ; sinon ne renvoie rien.
local function appeler(chemin, ...)
	local fonction = ns.Resoudre(chemin)
	if type(fonction) ~= "function" then return nil end
	return fonction(...)
end
S.Appeler = appeler

---------------------------------------------------------------------------
-- Apparence : les trois réglages de la fenêtre (fond, animations, sons), rangés dans ZantDB.fenetre
---------------------------------------------------------------------------
-- fond : « classe » (défaut), « zone » ou « aucun » ; animations et sons : true (défaut) ou false.
local APPARENCE = { fond = "classe", animations = true, sons = true }
local FONDS = { classe = true, zone = true, aucun = true }
local surApparence -- posé plus bas : ce que la fenêtre fait quand un réglage change

-- La valeur d'un réglage d'apparence ; son défaut tant que rien n'est enregistré (ou si la valeur est abîmée).
function S.Apparence(cle)
	local memoire = type(ZantDB) == "table" and ZantDB.fenetre
	local valeur
	if type(memoire) == "table" then valeur = memoire[cle] end
	if cle == "fond" then
		if FONDS[valeur] then return valeur end
		return APPARENCE.fond
	end
	if valeur == nil then return APPARENCE[cle] end
	return valeur == true
end

-- Change un réglage d'apparence ; la fenêtre suit tout de suite.
function S.ReglerApparence(cle, valeur)
	if APPARENCE[cle] == nil then return end
	if cle == "fond" then
		if not FONDS[valeur] then return end
	else
		valeur = valeur == true
	end
	ZantDB.fenetre[cle] = valeur
	if surApparence then surApparence(cle) end
end

-- Les sons de la fenêtre : ceux des panneaux du jeu. La table SOUNDKIT :
-- Blizzard_SharedXML/Mainline/SoundKitConstants.lua:2 (lignes 36-38 et 48-49 pour ceux-ci), chargée
-- sur ce client (Blizzard_SharedXML.toc:163) et employée par ses fichiers : ouverture et fermeture,
-- Blizzard_InspectUI/Camelot/Blizzard_InspectUI.lua:136 et 146 ; onglet, Blizzard_FriendsFrame/Camelot/
-- FriendsFrame.lua:395 ; case cochée ou décochée, Blizzard_CharacterCreate/Camelot/Blizzard_CharacterCreate.lua:3061-3063.
local SONS = {
	ouvrir = "IG_CHARACTER_INFO_OPEN", fermer = "IG_CHARACTER_INFO_CLOSE", page = "IG_CHARACTER_INFO_TAB",
	oui = "IG_MAINMENU_OPTION_CHECKBOX_ON", non = "IG_MAINMENU_OPTION_CHECKBOX_OFF",
}
S.SONS = SONS -- lecture seule, pour les essais

-- Joue un son de la fenêtre : « ouvrir », « fermer », « page », « oui », « non ». Rien si le
-- réglage « Sons de la fenêtre » est sur Non, ou si le jeu n'a pas ce son. Renvoie true s'il est parti.
-- PlaySound(son, "SFX") : SoundDocumentation.lua:52-65 ; le canal « SFX » (celui des effets sonores
-- du jeu : son volume et sa coupure s'appliquent) est écrit ainsi dans Blizzard_FrameXML/Timer.lua:328.
function S.Son(nom)
	if not SONS[nom] or not S.Apparence("sons") then return false end
	local son = S.Nombre(ns.Resoudre("SOUNDKIT." .. SONS[nom]))
	if not son or type(ns.Resoudre("PlaySound")) ~= "function" then return false end
	appeler("PlaySound", son, "SFX")
	return true
end

-- Les mesures d'un atlas, ou nil s'il n'existe pas sur ce client
-- (C_Texture.GetAtlasInfo : TextureUtilsDocumentation.lua:75 ; même test dans
-- Blizzard_InspectUI/Camelot/InspectPVPFrame.lua:56).
function S.AtlasInfo(nom)
	if type(nom) ~= "string" then return nil end
	local info = appeler("C_Texture.GetAtlasInfo", nom)
	if type(info) ~= "table" then return nil end
	return info
end

-- Pose dans une texture le premier candidat utilisable, sinon l'icône par défaut.
-- Un candidat : un nom d'atlas (vérifié), un chemin de fichier (il contient « \ » ou « / »),
-- un numéro de fichier, ou une fonction qui renvoie l'un des trois (ou nil).
-- Renvoie ce qui a été posé.
function S.Icone(texture, candidats)
	if type(candidats) ~= "table" then candidats = { candidats } end
	for i = 1, #candidats do
		local candidat = candidats[i]
		if type(candidat) == "function" then candidat = candidat() end
		if candidat ~= nil and not secret(candidat) then
			if type(candidat) == "number" or (type(candidat) == "string" and candidat:find("[\\/]")) then
				texture:SetTexture(candidat)
				texture:SetTexCoord(0, 1, 0, 1)
				return candidat
			elseif S.AtlasInfo(candidat) then
				texture:SetAtlas(candidat)
				return candidat
			end
		end
	end
	texture:SetTexture(S.ICONE_DEFAUT)
	texture:SetTexCoord(0, 1, 0, 1)
	return S.ICONE_DEFAUT
end

-- L'icône de la classe du personnage : atlas « groupfinder-icon-class-<classe> »
-- (Blizzard_GroupFinder_VanillaStyle/Blizzard_LFGVanilla_Browse.lua:24).
local function iconeDeClasse()
	local _, fichier = S.Classe()
	return fichier and ("groupfinder-icon-class-" .. fichier:lower()) or nil
end

-- L'icône du sort Pêche (7620 : prouvé par la sonde ; C_Spell.GetSpellTexture : SpellDocumentation.lua:595).
local function iconeDePeche()
	return S.Nombre((appeler("C_Spell.GetSpellTexture", 7620)))
end

-- Icône de chaque page et de chaque module, par identifiant. Une page peut donner la sienne
-- (champ `icone` de ns.Page) ; sinon celle-ci, sinon le point d'interrogation.
S.ICONES = {
	-- pages
	accueil = { iconeDeClasse, ICONES .. "Achievement_General_StayClassy" }, -- Blizzard_Communities/CommunitiesFrame.lua:1439
	chronique = { ICONES .. "INV_Misc_Note_06" },                             -- Blizzard_EventTrace/Blizzard_EventTrace.toc:7
	economie = { "coin-gold", ICONES .. "INV_Misc_Coin_17" },                 -- Blizzard_MailFrame/MailFrame.xml:476 ; Blizzard_GroupFinder/Shared/LFGFrame.lua:460
	emotes = { ICONES .. "UI_Chat" },                                         -- Blizzard_GamepadActionBars/TargetActionBars/ShortcutsActionBar.lua:84
	peche = { iconeDePeche, "Profession-overview-card-generic-fishing" },      -- Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBookTemplates.xml:262
	situations = { ICONES .. "Ability_Stealth" },                             -- Blizzard_UnitFrame/Mainline/CompactArenaFrame.xml:144
	minimap = { "ui-hud-minimap-tracking-button", ICONES .. "Ability_Tracking" }, -- Blizzard_Minimap/Camelot/MinimapTrackingButton.lua:2 ; Blizzard_ActionBar/Shared/PetActionBar.lua:9
	sources = { ICONES .. "ui-hud-actionbar-bag" },                           -- Blizzard_MainMenuBarBagButtons/Camelot/MainMenuBarBagButtons.xml:79
	donjons = { "Dungeon", ICONES .. "INV_Misc_Key_05" },                     -- Blizzard_UIPanels_Game/Camelot/MapLegendFrameData.lua:4 ; Blizzard_PetBattleUI/Shared/Blizzard_PetBattleUI.lua:895
	equipement = { ICONES .. "INV_Helmet_08" },                               -- Blizzard_GroupFinder/Mainline/PVEFrame.lua:188
	quetes = { "TurnInQuest", ICONES .. "Achievement_Quests_Completed_06" },  -- MapLegendFrameData.lua:1 ; Blizzard_GlueXML/Mainline/CharacterSelect.lua:1150
	reglages = { "OptionsIcon-Brown", ICONES .. "INV_MISC_WRENCH_01" },       -- Blizzard_GroupFinder_VanillaStyle/Classic/Blizzard_LFGVanilla_ParentFrame.xml:11 ; Blizzard_Console/Blizzard_Console.xml:248
	-- modules sans page à leur nom
	camera = { ICONES .. "Ability_Hunter_Pet_Goto" },                         -- Blizzard_ActionBar/Shared/PetActionBar.lua:12
	etincelles = { ICONES .. "spell_holy_surgeoflight" },                     -- Blizzard_GlueXML/Mainline/CharacterSelect.lua:1163
	vente = { "coin-silver", ICONES .. "INV_Misc_Coin_18" },                  -- Blizzard_FrameXML/Mainline/CoinPickupFrame.xml:19 ; LFGFrame.lua:458
	branchements = { ICONES .. "inv_misc_enggizmos_19" },                     -- Blizzard_Collections/Classic/Blizzard_HeirloomCollection.lua:20
	emotesFenetre = { ICONES .. "UI_Chat" },                                  -- comme « emotes » ci-dessus
	-- lignes de l'accueil et types d'entrées de la chronique
	niveau = { ICONES .. "XP_Icon" },                                         -- Blizzard_AdventureMap/AM_QuestDialog.lua:113
	durabilite = { ICONES .. "Ability_Defend" },                              -- Blizzard_ActionBar/Shared/PetActionBar.lua:3
	sacs = { ICONES .. "ui-hud-actionbar-bag" },
	session = { ICONES .. "INV_Misc_PocketWatch_01" },                        -- Blizzard_TimeManager/Mainline/Blizzard_TimeManager.xml:56
	mort = { ICONES .. "spell_holy_guardianspirit" },                         -- Blizzard_FrameXML/GhostFrame.xml:19
	boss = { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },           -- Blizzard_ChatFrameBase/Shared/ChatFrameConstants.lua:38
	butin = { ICONES .. "ui-hud-actionbar-bag" },
	entree = { "Dungeon", ICONES .. "INV_Misc_Key_05" },
	sortie = { ICONES .. "Spell_Shadow_Teleport" },                           -- Blizzard_ActionBar/Shared/PetActionBar.lua:11
	zone = { "ui-hud-minimap-tracking-button", ICONES .. "Ability_Tracking" },
}

-- L'icône d'une entrée de la chronique : celle de l'objet pour un butin
-- (C_Item.GetItemIconByID : ItemDocumentation.lua:611), sinon celle de son type.
function S.IconeEntree(texture, entree)
	local candidats = {}
	if entree.type == "butin" and S.Nombre(entree.id) then
		candidats[1] = S.Nombre((appeler("C_Item.GetItemIconByID", entree.id)))
	end
	for _, candidat in ipairs(S.ICONES[entree.type] or {}) do candidats[#candidats + 1] = candidat end
	return S.Icone(texture, candidats)
end

-- Illustration de fond selon la classe : les fonds de l'arbre de talents
-- (Blizzard_PlayerSpells/Mainline/ClassTalents/Blizzard_ClassTalentUtil.lua:20-83 ; celui du
-- druide est aussi cité par Blizzard_PlayerSpells/Camelot/ClassTalents/Blizzard_ClassTalentsFrame.xml:186).
local ART_CLASSE = {
	WARRIOR = "talents-background-warrior-arms", PALADIN = "talents-background-paladin-retribution",
	HUNTER = "talents-background-hunter-beastmastery", ROGUE = "talents-background-rogue-assassination",
	PRIEST = "talents-background-priest-holy", SHAMAN = "talents-background-shaman-elemental",
	MAGE = "talents-background-mage-frost", WARLOCK = "talents-background-warlock-affliction",
	DRUID = "talents-background-druid-restoration", DEATHKNIGHT = "talents-background-deathknight-frost",
	MONK = "talents-background-monk-windwalker", DEMONHUNTER = "talents-background-demonhunter-havoc",
	EVOKER = "talents-background-evoker-devastation",
}
-- Replis communs : Blizzard_ClassTalentsFrame.xml:177 (Camelot), Blizzard_UIPanels_Game/Camelot/CharacterFrame.xml:415.
local ART_COMMUN = { "Talents-Background-c60", "UI-Character-Info-General-BG" }

-- La classe du personnage : nom affiché, nom de fichier (« DRUID »), et sa couleur.
-- UnitClass : UnitDocumentation.lua:911 (le nom affiché peut être secret, pas le nom de fichier).
-- RAID_CLASS_COLORS : Blizzard_SharedXML/ClassColors.lua:1, lu comme PaperDollFrame.lua:495 (Camelot).
S.TITRE_FENETRE = "L'Échoppe du bon Zantar, bricoles et merveilles pour aventuriers"

function S.Classe()
	local nom, fichier = appeler("UnitClass", "player")
	nom, fichier = S.Texte(nom), S.Texte(fichier)
	local r, v, b = S.OR[1], S.OR[2], S.OR[3]
	local couleurs = ns.Resoudre("RAID_CLASS_COLORS")
	local couleur = fichier and type(couleurs) == "table" and couleurs[fichier]
	if type(couleur) == "table" and S.Nombre(couleur.r) and S.Nombre(couleur.g) and S.Nombre(couleur.b) then
		r, v, b = couleur.r, couleur.g, couleur.b
	end
	return nom, fichier, r, v, b
end

-- Les atlas d'illustration à essayer pour ce personnage, du plus personnel au plus commun.
function S.Illustrations()
	local _, fichier = S.Classe()
	local liste = {}
	if fichier then
		liste[#liste + 1] = ART_CLASSE[fichier]
		liste[#liste + 1] = ("UI-Character-Info-%s-BG"):format(fichier) -- Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua:141
	end
	for _, nom in ipairs(ART_COMMUN) do liste[#liste + 1] = nom end
	return liste
end

-- Calcul pur : les coordonnées d'un morceau d'image (gauche, droite, haut, bas, de taille
-- `largeurImage` x `hauteurImage`) rognées au centre pour couvrir un rectangle
-- `largeur` x `hauteur` sans déformer l'image.
function S.Rogner(gauche, droite, haut, bas, largeurImage, hauteurImage, largeur, hauteur)
	local voulu, reel = largeur / hauteur, largeurImage / hauteurImage
	if reel > voulu then
		local marge = (droite - gauche) * (1 - voulu / reel) / 2
		return gauche + marge, droite - marge, haut, bas
	end
	local marge = (bas - haut) * (1 - reel / voulu) / 2
	return gauche, droite, haut + marge, bas - marge
end

-- Montre dans `texture` le premier atlas existant de la liste, rogné pour couvrir
-- `largeur` x `hauteur`. Renvoie son nom, ou nil si aucun n'existe (la texture est alors cachée).
function S.Couvrir(texture, atlas, largeur, hauteur)
	for i = 1, #atlas do
		local nom = atlas[i]
		local info = S.AtlasInfo(nom)
		if info then
			local g, d, h, b = S.Nombre(info.leftTexCoord), S.Nombre(info.rightTexCoord), S.Nombre(info.topTexCoord), S.Nombre(info.bottomTexCoord)
			local l, t = S.Nombre(info.width), S.Nombre(info.height)
			local fichier = info.file or info.filename
			if g and d and h and b and l and t and l > 0 and t > 0 and largeur > 0 and hauteur > 0 and fichier ~= nil and not secret(fichier) then
				texture:SetTexture(fichier)
				texture:SetTexCoord(S.Rogner(g, d, h, b, l, t, largeur, hauteur))
			else
				texture:SetAtlas(nom)
			end
			texture:Show()
			return nom
		end
	end
	texture:Hide()
	return nil
end

-- Les atlas à essayer pour le fond des pages, selon la classe : d'abord le fond de l'arbre de
-- talents de CE client (« talent-background-<classe> » : Blizzard_PlayerSpells/Camelot/ClassTalents/
-- Blizzard_ClassTalentUtil.lua:15-39, fichier chargé ici : Blizzard_PlayerSpells.toc:9), puis les
-- illustrations déjà employées par l'en-tête.
function S.Fonds()
	local _, fichier = S.Classe()
	local liste = {}
	if fichier then liste[1] = "talent-background-" .. fichier:lower() end
	for _, nom in ipairs(S.Illustrations()) do liste[#liste + 1] = nom end
	return liste
end

-- Calcul pur : comment poser les tuiles d'une carte du jeu pour qu'elle couvre un rectangle
-- `largeur` x `hauteur` sans se déformer (rognée au centre). La carte mesure `largeurCarte` x
-- `hauteurCarte`, découpée en tuiles de `largeurTuile` x `hauteurTuile` rangées ligne par ligne
-- (même numérotation que Blizzard_MapCanvas/Blizzard_MapCanvasDetailLayer.lua:53-67).
-- Renvoie une liste de { rang = numéro de la tuile, x, y = coin haut gauche dans le rectangle (y vers
-- le bas), largeur, hauteur = taille à l'écran, gauche, droite, haut, bas = morceau de la tuile à montrer }.
function S.Tuiles(largeurCarte, hauteurCarte, largeurTuile, hauteurTuile, largeur, hauteur)
	local liste = {}
	local echelle = math.max(largeur / largeurCarte, hauteur / hauteurCarte)
	-- Le morceau de carte visible, en pixels de carte.
	local vueG = (largeurCarte - largeur / echelle) / 2
	local vueH = (hauteurCarte - hauteur / echelle) / 2
	local vueD, vueB = vueG + largeur / echelle, vueH + hauteur / echelle
	local colonnes, rangees = math.ceil(largeurCarte / largeurTuile), math.ceil(hauteurCarte / hauteurTuile)
	for rangee = 1, rangees do
		for colonne = 1, colonnes do
			local g, h = (colonne - 1) * largeurTuile, (rangee - 1) * hauteurTuile
			local vg, vd = math.max(g, vueG), math.min(g + largeurTuile, vueD)
			local vh, vb = math.max(h, vueH), math.min(h + hauteurTuile, vueB)
			if vd > vg and vb > vh then
				liste[#liste + 1] = {
					rang = (rangee - 1) * colonnes + colonne,
					x = (vg - vueG) * echelle, y = (vh - vueH) * echelle,
					largeur = (vd - vg) * echelle, hauteur = (vb - vh) * echelle,
					gauche = (vg - g) / largeurTuile, droite = (vd - g) / largeurTuile,
					haut = (vh - h) / hauteurTuile, bas = (vb - h) / hauteurTuile,
				}
			end
		end
	end
	return liste
end

-- Un trait horizontal doré, d'un bord à l'autre de `cadre`, à la hauteur `y`.
function S.Trait(cadre, y, alpha)
	local trait = cadre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", cadre, "TOPLEFT", 4, y)
	trait:SetPoint("TOPRIGHT", cadre, "TOPRIGHT", -8, y)
	trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], alpha or 0.35)
	return trait
end

-- Un titre de section : icône facultative, texte en grand, trait dessous. Occupe 26 pixels.
-- `x`, `y` : coin haut gauche, relatif à `parent` (par défaut `cadre`) ; le trait va jusqu'à son bord droit.
function S.Titre(cadre, texte, x, y, icone, parent)
	parent = parent or cadre
	local decalage = 0
	local titre = cadre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	if icone then
		local image = cadre:CreateTexture(nil, "ARTWORK")
		image:SetSize(22, 22)
		image:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y + 2)
		S.Icone(image, icone)
		decalage = 28
	end
	titre:SetPoint("TOPLEFT", parent, "TOPLEFT", x + decalage, y)
	titre:SetText(texte)
	local trait = cadre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y - 24)
	trait:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -4, y - 24)
	trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)
	return titre
end

-- Un panneau sombre derrière un bloc, pour le détacher du fond illustré.
function S.Panneau(cadre, alpha)
	local fond = cadre:CreateTexture(nil, "BACKGROUND")
	fond:SetAllPoints(cadre)
	fond:SetColorTexture(0, 0, 0, alpha or 0.35)
	return fond
end

-- Une barre de progression avec son lisere et un texte centré.
-- StatusBar et ses méthodes : SimpleStatusBarAPIDocumentation.lua:229-355.
function S.Barre(parent, hauteur)
	local barre = CreateFrame("StatusBar", nil, parent)
	barre:SetHeight(hauteur or 14)
	barre:SetStatusBarTexture(S.TEXTURE_BARRE)
	barre:SetMinMaxValues(0, 1)
	barre:SetValue(0)
	local lisere = barre:CreateTexture(nil, "BACKGROUND", nil, -1)
	lisere:SetPoint("TOPLEFT", barre, "TOPLEFT", -1, 1)
	lisere:SetPoint("BOTTOMRIGHT", barre, "BOTTOMRIGHT", 1, -1)
	lisere:SetColorTexture(0.45, 0.38, 0.2, 0.9)
	local fond = barre:CreateTexture(nil, "BACKGROUND")
	fond:SetAllPoints(barre)
	fond:SetColorTexture(0.05, 0.05, 0.05, 0.9)
	barre.texte = barre:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	barre.texte:SetPoint("CENTER", barre, "CENTER", 0, 0)
	return barre
end

-- Remplit une barre : `part` de 0 à 1 (nil ou secrète : barre vide), texte, couleur { r, v, b }.
function S.ReglerBarre(barre, part, texte, couleur)
	part = S.Nombre(part)
	if part then part = math.min(math.max(part, 0), 1) end
	couleur = couleur or S.OR
	barre.part = part
	barre:SetValue(part or 0)
	barre:SetStatusBarColor(couleur[1], couleur[2], couleur[3])
	barre.texte:SetText(texte or "")
end

-- La couleur d'un état qui se dégrade : vert, orange sous `moyen`, rouge sous `bas`.
function S.CouleurEtat(part, moyen, bas)
	if not part then return S.GRIS end
	if part < (bas or 0.25) then return S.ROUGE end
	if part < (moyen or 0.5) then return S.ORANGE end
	return S.VERT
end

-- Une somme avec les pièces du jeu quand GetMoneyString existe (Blizzard_SharedXML/FormattingUtil.lua:72),
-- sinon en toutes lettres (« 12 po 34 pa 56 pc »). `avecSigne` : « + » et vert pour un gain,
-- « - » et rouge pour une perte.
function S.Or(cuivre, avecSigne)
	local C = ns.EconomieCalculs
	cuivre = S.Nombre(cuivre)
	if not cuivre then return "?" end
	local entier = math.floor(math.abs(cuivre) + 0.5)
	local pieces = S.Texte((appeler("GetMoneyString", entier, true)))
	if not pieces then return C.Or(cuivre, avecSigne) end
	if entier == 0 then return pieces end
	if cuivre < 0 then return "|cffff5050-" .. pieces .. "|r" end
	if avecSigne then return "|cff50e050+" .. pieces .. "|r" end
	return pieces
end

---------------------------------------------------------------------------
-- Interrupteur et sélecteur : les mêmes dans toutes les pages
---------------------------------------------------------------------------
-- Le dessin : une plaque sombre à liseré doré (la bordure des infobulles du jeu), une gemme
-- ronde qui glisse d'un côté à l'autre (la pastille verte « en ligne » de la liste d'amis), le
-- texte en police du jeu. Vert = oui, rouge = non (ou gris). La gemme est LE MÊME rond dans les
-- trois tons : le jeu n'a pas de jumelle rouge unie (sa pastille rouge « occupé », StatusIcon-DnD,
-- porte un trait), donc la pastille verte est passée en gris puis teintée. Que des fichiers du
-- jeu, aucun atlas ; sans le modèle de bordure, un liseré uni.
local INTER = {
	GEMME = "Interface\\FriendsFrame\\StatusIcon-Online", -- Blizzard_FriendsFrame/Camelot/FriendsFrame.lua:19
	-- Par ton : la teinte posée sur la pastille passée en gris ; pas de teinte = la pastille telle quelle.
	-- SetDesaturated : Blizzard_APIDocumentationGenerated/SimpleTextureBaseAPIDocumentation.lua:417 ;
	-- SetVertexColor : SimpleRegionAPIDocumentation.lua:191.
	TEINTES = {
		rouge = { 1, 0.22, 0.16 },
		gris = { 0.78, 0.78, 0.78 },
	},
	BORD = "Interface\\Tooltips\\UI-Tooltip-Border",          -- Blizzard_SharedXML/Backdrop.lua:134
	SURVOL = "Interface\\Buttons\\UI-Panel-Button-Highlight", -- Blizzard_SharedXML/SharedBasicControls.xml:18-19
	-- Par ton : le fond de la plaque, le liseré, le texte.
	TONS = {
		vert = { fond = { 0.04, 0.21, 0.06 }, bord = { 1, 0.82, 0 }, texte = { 1, 0.82, 0 } },
		rouge = { fond = { 0.27, 0.05, 0.04 }, bord = { 0.85, 0.62, 0.25 }, texte = { 0.95, 0.62, 0.55 } },
		gris = { fond = { 0.13, 0.13, 0.13 }, bord = { 0.6, 0.55, 0.42 }, texte = { 0.72, 0.72, 0.72 } },
		eteint = { fond = { 0.1, 0.1, 0.1 }, bord = { 0.4, 0.4, 0.4 }, texte = { 0.5, 0.5, 0.5 } },
		plaque = { fond = { 0.06, 0.05, 0.03 }, bord = { 1, 0.82, 0 } }, -- le sélecteur
		choisi = { fond = { 0.42, 0.31, 0.03 }, texte = { 1, 1, 1 } },
		libre = { texte = { 0.85, 0.7, 0.3 } },
	},
}
S.INTERRUPTEUR = INTER -- pour les essais

local function policeDe(hauteur)
	if hauteur >= 30 then return "GameFontNormalLarge" end
	if hauteur < 20 then return "GameFontNormalSmall" end
	return "GameFontNormal"
end

-- La plaque : un cadre du type voulu, son fond (texture à nous, dont la couleur dit l'état) et son
-- liseré. Le modèle « BackdropTemplate » (Blizzard_SharedXML/Backdrop.xml:5 ; SetBackdrop et
-- SetBackdropBorderColor : Backdrop.lua:336 et 429) n'est demandé que s'il existe.
-- Tout ce que le composant garde pour lui est rangé dans `plaque.pieces` : une page peut poser ses
-- propres champs sur le cadre rendu (texte, fond, actif…) sans rien casser.
local function creerPlaque(sorte, parent, largeur, hauteur)
	local avecBord = type(ns.Resoudre("BackdropTemplateMixin")) == "table"
	local plaque = CreateFrame(sorte, nil, parent, avecBord and "BackdropTemplate" or nil)
	plaque:SetSize(largeur, hauteur)
	local pieces = { utilisable = true }
	plaque.pieces = pieces
	pieces.fond = plaque:CreateTexture(nil, "BACKGROUND")
	if avecBord and type(plaque.SetBackdrop) == "function" and type(plaque.SetBackdropBorderColor) == "function" then
		pieces.fond:SetPoint("TOPLEFT", plaque, "TOPLEFT", 3, -3)
		pieces.fond:SetPoint("BOTTOMRIGHT", plaque, "BOTTOMRIGHT", -3, 3)
		plaque:SetBackdrop({ edgeFile = INTER.BORD, edgeSize = 12, tileEdge = true })
		pieces.bordPose = true
	else
		-- Repli : un liseré uni d'un pixel, derrière le fond.
		pieces.fond:SetPoint("TOPLEFT", plaque, "TOPLEFT", 1, -1)
		pieces.fond:SetPoint("BOTTOMRIGHT", plaque, "BOTTOMRIGHT", -1, 1)
		pieces.lisere = plaque:CreateTexture(nil, "BACKGROUND", nil, -1)
		pieces.lisere:SetAllPoints(plaque)
	end
	return plaque, pieces
end

local function teinterPlaque(plaque, ton)
	local pieces = plaque.pieces
	pieces.fond:SetColorTexture(ton.fond[1], ton.fond[2], ton.fond[3], 0.95)
	if pieces.bordPose then
		plaque:SetBackdropBorderColor(ton.bord[1], ton.bord[2], ton.bord[3], 1)
	else
		pieces.lisere:SetColorTexture(ton.bord[1] * 0.6, ton.bord[2] * 0.6, ton.bord[3] * 0.6, 1)
	end
end

-- La lueur des boutons du jeu, au survol.
local function poserSurvol(bouton)
	local survol = bouton:CreateTexture(nil, "HIGHLIGHT")
	survol:SetPoint("TOPLEFT", bouton, "TOPLEFT", 2, -2)
	survol:SetPoint("BOTTOMRIGHT", bouton, "BOTTOMRIGHT", -2, 2)
	survol:SetTexture(INTER.SURVOL)
	survol:SetTexCoord(0, 0.625, 0, 0.6875)
	survol:SetBlendMode("ADD")
	return survol
end

local function dessinerInterrupteur(b)
	local p = b.pieces
	local oui = b.etat == true
	b.ton = oui and "vert" or p.tonNon
	local ton = INTER.TONS[p.utilisable and b.ton or "eteint"]
	teinterPlaque(b, ton)
	-- Le même rond pour tous les tons : vert tel quel, sinon passé en gris et teinté.
	p.tonGemme = p.utilisable and b.ton or "gris"
	local teinte = INTER.TEINTES[p.tonGemme]
	p.gemme:SetDesaturated(teinte ~= nil)
	if teinte then
		p.gemme:SetVertexColor(teinte[1], teinte[2], teinte[3])
	else
		p.gemme:SetVertexColor(1, 1, 1)
	end
	p.gemme:ClearAllPoints()
	p.texte:ClearAllPoints()
	local place = p.tailleGemme + 9 -- la gemme et ses marges
	if oui then
		p.gemme:SetPoint("RIGHT", b, "RIGHT", -5, 0)
		p.texte:SetPoint("LEFT", b, "LEFT", 6, 0)
		p.texte:SetPoint("RIGHT", b, "RIGHT", -place, 0)
	else
		p.gemme:SetPoint("LEFT", b, "LEFT", 5, 0)
		p.texte:SetPoint("LEFT", b, "LEFT", place, 0)
		p.texte:SetPoint("RIGHT", b, "RIGHT", -6, 0)
	end
	p.texte:SetTextColor(ton.texte[1], ton.texte[2], ton.texte[3])
	b:SetAlpha(p.utilisable and 1 or 0.7)
end

-- Crée un interrupteur à deux états. Bouton ordinaire (jamais sécurisé).
-- options : { largeur = nombre (défaut 96), hauteur = nombre (défaut 24),
--             texteOui = "Oui", texteNon = "Non",
--             non = "rouge" | "gris"   (couleur de l'état Non ; défaut "rouge"),
--             surClic = function(bouton) end }
-- Le bouton rendu porte :
--   b:Regler(etat)         etat : true / false ; met à jour l'aspect et le texte
--   b:Regler(etat, texte)  idem avec un texte imposé (« Affiché », « Caché »)
--   b:Activer(utilisable)  false : grisé, ne réagit plus au clic
--   b:Texte()              le texte affiché
--   b.etat                 le dernier état réglé ; b.ton : « vert », « rouge » ou « gris »
--   b.pieces               ce que le composant garde pour lui (texte, gemme, fond…) : ne pas y toucher.
-- `surClic` est appelé au clic gauche quand l'interrupteur est utilisable. L'interrupteur ne
-- change PAS d'état tout seul : la page relit l'état réel puis appelle `Regler`.
-- Le clic du joueur fait le bruit d'une case du jeu (S.Son : « oui » si l'interrupteur était sur
-- Non, « non » sinon) ; un `Regler` par code est silencieux.
function S.Interrupteur(parent, options)
	options = options or {}
	local largeur, hauteur = options.largeur or 96, options.hauteur or 24
	local b, p = creerPlaque("Button", parent, largeur, hauteur)
	p.texteOui, p.texteNon = options.texteOui or "Oui", options.texteNon or "Non"
	p.tonNon = options.non == "gris" and "gris" or "rouge"
	p.surClic = options.surClic
	b.etat = false

	p.tailleGemme = math.max(10, math.min(hauteur - 8, 22))
	p.gemme = b:CreateTexture(nil, "ARTWORK")
	p.gemme:SetSize(p.tailleGemme, p.tailleGemme)
	p.gemme:SetTexture(INTER.GEMME)
	p.texte = b:CreateFontString(nil, "OVERLAY", policeDe(hauteur))
	p.texte:SetJustifyH("CENTER")
	p.texte:SetWordWrap(false)
	poserSurvol(b)

	function b:Regler(etat, texte)
		self.etat = etat == true
		p.ecrit = texte or (self.etat and p.texteOui or p.texteNon)
		p.texte:SetText(p.ecrit)
		dessinerInterrupteur(self)
	end

	function b:Activer(utilisable)
		p.utilisable = utilisable ~= false
		self:SetEnabled(p.utilisable)
		dessinerInterrupteur(self)
	end

	function b:Texte()
		return p.ecrit
	end

	b:SetScript("OnClick", function(self, bouton)
		if bouton ~= nil and bouton ~= "LeftButton" then return end
		if not p.utilisable then return end
		S.Son(self.etat and "non" or "oui")
		if p.surClic then p.surClic(self) end
	end)

	b:Regler(false)
	return b
end

local function dessinerSelecteur(s)
	local utilisable = s.pieces.utilisable
	teinterPlaque(s, INTER.TONS[utilisable and "plaque" or "eteint"])
	for _, segment in ipairs(s.segments) do
		local choisi = segment.valeur == s.valeur
		local ton = INTER.TONS[(not utilisable and "eteint") or (choisi and "choisi") or "libre"]
		if choisi then segment.marque:Show() else segment.marque:Hide() end
		segment.marque:SetAlpha(utilisable and 0.95 or 0.4)
		segment.texte:SetTextColor(ton.texte[1], ton.texte[2], ton.texte[3])
		segment:SetEnabled(utilisable)
	end
	s:SetAlpha(utilisable and 1 or 0.7)
end

-- Crée un sélecteur à plusieurs positions, du même dessin : des segments côte à côte dans une
-- plaque, le segment courant éclairé d'or.
-- options : { choix = { { valeur = …, texte = "…" }, … }, largeur = nombre (défaut 80 par choix),
--             hauteur = nombre (défaut 24), surChoix = function(valeur) end }
-- Le cadre rendu porte :
--   s:Regler(valeur)       met en évidence la position courante (aucune si la valeur est inconnue)
--   s:Activer(utilisable)  false : grisé, ne réagit plus au clic
--   s:Segment(valeur)      le bouton de cette position (un vrai Button), ou nil
--   s.valeur               la dernière valeur réglée ; s.segments : les boutons, dans l'ordre
--                          (chacun porte `valeur` et `texte`, son FontString).
-- `surChoix` est appelé au clic gauche sur un segment ; le sélecteur ne change pas tout seul.
function S.Selecteur(parent, options)
	options = options or {}
	local choix = options.choix or {}
	local nombre = math.max(#choix, 1)
	local largeur, hauteur = options.largeur or (80 * nombre), options.hauteur or 24
	local s, p = creerPlaque("Frame", parent, largeur, hauteur)
	p.surChoix = options.surChoix
	s.segments = {}

	local pas = (largeur - 6) / nombre
	for i, element in ipairs(choix) do
		local segment = CreateFrame("Button", nil, s)
		segment:SetSize(pas, hauteur - 6)
		segment:SetPoint("LEFT", s, "LEFT", 3 + (i - 1) * pas, 0)
		segment.valeur = element.valeur
		segment.marque = segment:CreateTexture(nil, "ARTWORK")
		segment.marque:SetAllPoints(segment)
		local dore = INTER.TONS.choisi.fond
		segment.marque:SetColorTexture(dore[1], dore[2], dore[3], 1)
		segment.texte = segment:CreateFontString(nil, "OVERLAY", policeDe(hauteur))
		segment.texte:SetPoint("LEFT", segment, "LEFT", 2, 0)
		segment.texte:SetPoint("RIGHT", segment, "RIGHT", -2, 0)
		segment.texte:SetJustifyH("CENTER")
		segment.texte:SetWordWrap(false)
		segment.texte:SetText(element.texte)
		poserSurvol(segment)
		if i > 1 then
			local trait = segment:CreateTexture(nil, "OVERLAY")
			trait:SetWidth(1)
			trait:SetPoint("TOPLEFT", segment, "TOPLEFT", 0, 0)
			trait:SetPoint("BOTTOMLEFT", segment, "BOTTOMLEFT", 0, 0)
			trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)
		end
		segment:SetScript("OnClick", function(_, bouton)
			if bouton ~= nil and bouton ~= "LeftButton" then return end
			if not p.utilisable then return end
			S.Son("oui")
			if p.surChoix then p.surChoix(element.valeur) end
		end)
		s.segments[i] = segment
	end

	function s:Regler(valeur)
		self.valeur = valeur
		dessinerSelecteur(self)
	end

	function s:Activer(utilisable)
		p.utilisable = utilisable ~= false
		dessinerSelecteur(self)
	end

	function s:Segment(valeur)
		for _, segment in ipairs(self.segments) do
			if segment.valeur == valeur then return segment end
		end
		return nil
	end

	dessinerSelecteur(s)
	return s
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
ns.pages = {} -- liste de définitions, triée par `ordre`

local fenetre, pageCourante
local entete = {} -- textures et textes de l'en-tête de la barre latérale

-- Dimensions, pour les pages qui logent la fenêtre d'un autre addon. `largeur` et `hauteur`
-- sont ramenées à la taille de l'écran à la création de la fenêtre s'il est plus petit.
ns.FENETRE = {
	largeur = LARGEUR, hauteur = HAUTEUR, barre = LARGEUR_BARRE,
	marges = MARGES,           -- de la zone de contenu, dans la fenêtre (à droite de la barre)
	entete = HAUTEUR_ENTETE,   -- hauteur de l'en-tête de la barre latérale
}

-- La fenêtre elle-même (nil tant qu'elle n'a jamais été ouverte) et la page affichée.
function ns.Fenetre() return fenetre end
function ns.PageCourante() return pageCourante end

-- Groupes de la barre latérale, dans l'ordre d'affichage. Une page dit le sien (champ `groupe`),
-- sinon il se déduit de son `ordre` : moins de 300, de 300 à 699, de 700 à 899, 900 et plus.
-- « Grimoires » : les pages qui logent les autres addons (id « addons », inchangé : les pages s'en servent).
local GROUPES = {
	{ id = "personnage", titre = "Mon personnage" },
	{ id = "addons", titre = "Grimoires" },
	{ id = "outils", titre = "Outils" },
	{ id = "reglages", titre = "Réglages" },
}
S.GROUPES = GROUPES -- lecture seule, pour les essais

local function groupeDe(page)
	for _, groupe in ipairs(GROUPES) do
		if page.groupe == groupe.id then return groupe.id end
	end
	local ordre = page.ordre or 100
	if ordre < 300 then return "personnage" end
	if ordre < 700 then return "outils" end
	if ordre < 900 then return "addons" end
	return "reglages"
end
S.GroupeDe = groupeDe

-- Définition : { id, titre, ordre, creer = function(cadre) end, afficher = function(cadre) end,
--                cacher = function(cadre) end, icone = , groupe = }
-- `creer` : une fois, à la première ouverture. `afficher` : à chaque affichage de la page.
-- `cacher` : quand on quitte la page ou qu'on ferme la fenêtre (pour ranger ce qu'on a sorti).
-- `icone` (facultatif) : un candidat ou une liste de candidats, voir S.Icone. `groupe` (facultatif) :
-- « personnage », « outils », « addons » ou « reglages ».
-- `fond` (facultatif) : le fond illustré que la page veut derrière elle, quel que soit le choix du
-- joueur (sauf « aucun », qui l'emporte toujours) : « classe », « zone », « aucun », un nom d'atlas,
-- une liste de noms d'atlas, ou une fonction qui renvoie l'un de ceux-là. Un atlas inconnu de ce
-- client est ignoré (on retombe sur le fond de classe). Pas de chemin de fichier : un fichier
-- absent ne se détecte pas.
-- `sansFondu` (facultatif) : true pour que la page apparaisse d'un coup, sans fondu.
function ns.Page(definition)
	ns.pages[#ns.pages + 1] = definition
	table.sort(ns.pages, function(a, b) return (a.ordre or 100) < (b.ordre or 100) end)
end

-- Prévient la page affichée qu'on la quitte (changement de page ou fermeture de la fenêtre).
local function quitterPage()
	if pageCourante and pageCourante.cadre and pageCourante.cacher then pageCourante.cacher(pageCourante.cadre) end
end

-- Le nom complet d'une unité : sur Forever un personnage a un prénom et un nom. UnitName les rend
-- tous les deux (le second n'est pas un royaume ici), et le jeu les colle avec son séparateur :
-- Blizzard_FrameXMLUtil/Camelot/NameUtil.lua:4-12 (fichier chargé seulement sur ce client :
-- Blizzard_FrameXMLUtil.toc:59), employé par le cadre du joueur (Blizzard_UnitFrame/Mainline/
-- UnitFrame.lua:158 puis 1094-1096). Refait ici plutôt qu'appelé : une valeur secrète ne se colle pas.
-- Séparateur introuvable (constante du client, sans définition dans le code Lua) : une espace.
local SEPARATEUR_NOM = "Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR"
function S.NomComplet(unite)
	local prenom, nom = appeler("UnitName", unite)
	prenom, nom = S.Texte(prenom), S.Texte(nom)
	if not prenom or not nom then return prenom end
	return prenom .. (S.Texte(ns.Resoudre(SEPARATEUR_NOM)) or " ") .. nom
end

-- Polices du nom, de la plus grande à la plus petite : la première qui tient dans la largeur.
local POLICES_NOM = { "GameFontNormalLarge", "GameFontNormal", "GameFontNormalSmall" }

-- Écrit le nom dans l'en-tête, en réduisant la police s'il déborde (un nom complet est long).
-- GetStringWidth : Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.lua:484 ; SetFontObject avec
-- un nom de police : Blizzard_AchievementUI/Mainline/Blizzard_AchievementUI.lua:577.
local function ecrireNom(texte)
	for _, police in ipairs(POLICES_NOM) do
		entete.nom:SetFontObject(police)
		entete.nom:SetText(texte)
		entete.policeNom = police
		local largeur = S.Nombre(entete.nom:GetStringWidth())
		if not largeur or largeur <= entete.largeurTexte then return end
	end
end

-- L'en-tête : portrait, nom, niveau, classe en couleur de classe, zone. Relu à chaque affichage.
-- SetPortraitTexture : UnitDocumentation.lua:572, employé comme Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua:150.
local function rafraichirEntete()
	if not entete.portrait then return end
	if type(ns.Resoudre("SetPortraitTexture")) == "function" then
		appeler("SetPortraitTexture", entete.portrait, "player")
		entete.portrait:SetTexCoord(0.03125, 0.96875, 0.03125, 0.96875)
	else
		S.Icone(entete.portrait, nil)
	end
	local nomClasse, _, r, v, b = S.Classe()
	ecrireNom(S.NomComplet("player") or "")
	local niveau = S.Nombre(appeler("UnitLevel", "player"))
	entete.niveau:SetText(niveau and ("Niveau " .. niveau) or "")
	entete.classe:SetText(nomClasse or "")
	entete.classe:SetTextColor(r, v, b)
	entete.zone:SetText(S.Texte(appeler("GetZoneText")) or "")
end

---------------------------------------------------------------------------
-- Fond illustré de la zone de contenu
---------------------------------------------------------------------------
-- Trois couches, toutes des textures de la fenêtre (rien n'est posé sur les pages) : l'image
-- (illustration de classe, ou carte de la zone en tuiles), un voile sombre, quatre dégradés qui
-- fondent l'image vers les bords. Sans image, tout est caché : il reste le fond uni du cadre.
local fond = { tuiles = {}, bords = {}, largeur = 0, hauteur = 0 }
local ALPHA_ILLUSTRATION, ALPHA_CARTE, ALPHA_VOILE, ALPHA_BORD = 0.32, 0.3, 0.3, 0.8
local TUILES_MAXI = 64

local function cacherTuiles(depuis)
	for i = depuis, #fond.tuiles do fond.tuiles[i]:Hide() end
end

local function ancrerFond(texture, x, y, largeur, hauteur)
	texture:ClearAllPoints()
	texture:SetPoint("TOPLEFT", fenetre, "TOPLEFT", LARGEUR_BARRE + 7 + x, -21 - y)
	texture:SetSize(largeur, hauteur)
end

-- La carte de la zone où se trouve le personnage, en fond. C'est le jeu qui dit quelle carte et
-- quelles images : aucune table zone → image à tenir. C_Map.GetBestMapForUnit : MapDocumentation.lua:49 ;
-- GetMapArtLayers : :152 (mesures : :733-745) ; GetMapArtLayerTextures : :135 ; employées ainsi par
-- Blizzard_MapCanvas/Blizzard_MapCanvasDetailLayer.lua:51-68. Renvoie « carte-<numéro> », ou nil si
-- le jeu ne donne pas de carte ici (rien n'est alors posé).
local function poserCarte()
	local carte = S.Nombre(appeler("C_Map.GetBestMapForUnit", "player"))
	if not carte then return nil end
	local couches = appeler("C_Map.GetMapArtLayers", carte)
	local couche = type(couches) == "table" and couches[1]
	if type(couche) ~= "table" then return nil end
	local lc, hc = S.Nombre(couche.layerWidth), S.Nombre(couche.layerHeight)
	local lt, ht = S.Nombre(couche.tileWidth), S.Nombre(couche.tileHeight)
	if not (lc and hc and lt and ht) or lc <= 0 or hc <= 0 or lt <= 0 or ht <= 0 then return nil end
	if fond.largeur <= 0 or fond.hauteur <= 0 then return nil end
	local images = appeler("C_Map.GetMapArtLayerTextures", carte, 1)
	if type(images) ~= "table" then return nil end
	local tuiles = S.Tuiles(lc, hc, lt, ht, fond.largeur, fond.hauteur)
	if #tuiles == 0 or #tuiles > TUILES_MAXI then return nil end
	for _, tuile in ipairs(tuiles) do
		local image = images[tuile.rang]
		if image == nil or secret(image) then return nil end
	end
	for i, tuile in ipairs(tuiles) do
		local texture = fond.tuiles[i]
		if not texture then
			texture = fenetre:CreateTexture(nil, "BACKGROUND", nil, 2)
			texture:SetAlpha(ALPHA_CARTE)
			fond.tuiles[i] = texture
		end
		ancrerFond(texture, tuile.x, tuile.y, tuile.largeur, tuile.hauteur)
		texture:SetTexture(images[tuile.rang])
		texture:SetTexCoord(tuile.gauche, tuile.droite, tuile.haut, tuile.bas)
		texture:Show()
	end
	cacherTuiles(#tuiles + 1)
	fond.nombreTuiles = #tuiles
	return "carte-" .. carte
end

-- Ce qu'il faut montrer derrière cette page : le « aucun » du joueur l'emporte, puis la demande
-- de la page, puis le choix du joueur.
local function choixDeFond(page)
	local voulu = S.Apparence("fond")
	if voulu == "aucun" then return "aucun" end
	local demande = page and page.fond
	if type(demande) == "function" then demande = demande() end
	if type(demande) == "string" or type(demande) == "table" then return demande end
	return voulu
end

-- Pose le fond de la page. Note dans l'en-tête ce qui est posé (`illustrationPosee` : nom d'atlas,
-- « carte-<numéro> » ou nil) et sa sorte (`fond` : « classe », « zone », « page » ou « uni »).
local function peindreFond(page)
	if not entete.illustration then return end
	local demande = choixDeFond(page)
	local pose, sorte
	if demande == "zone" then
		pose = poserCarte()
		if pose then sorte = "zone" end
	end
	if pose then
		entete.illustration:Hide()
	else
		cacherTuiles(1)
		fond.nombreTuiles = 0
		if demande == "aucun" then
			entete.illustration:Hide()
		else
			local liste = {}
			if type(demande) == "table" then
				for _, nom in ipairs(demande) do liste[#liste + 1] = nom end
			elseif demande ~= "zone" and demande ~= "classe" then
				liste[1] = demande
			end
			local propres = {}
			for _, nom in ipairs(liste) do propres[nom] = true end
			for _, nom in ipairs(S.Fonds()) do liste[#liste + 1] = nom end
			pose = S.Couvrir(entete.illustration, liste, fond.largeur, fond.hauteur)
			if pose then sorte = propres[pose] and "page" or "classe" end
		end
	end
	entete.illustrationPosee, entete.fond = pose, sorte or "uni"
	if pose then fond.voile:Show() else fond.voile:Hide() end
	for _, bord in ipairs(fond.bords) do
		if pose then bord:Show() else bord:Hide() end
	end
end

-- Crée les couches du fond. Dégradés : SetGradient (SimpleTextureBaseAPIDocumentation.lua:439-449)
-- avec deux couleurs de CreateColor (Blizzard_SharedXMLBase/Color.lua:3), comme
-- Blizzard_NamePlates/Blizzard_NamePlates.lua:657 ; « HORIZONTAL » va de la gauche à la droite,
-- « VERTICAL » du bas vers le haut. Sans ces deux fonctions : pas de dégradé, le voile seul.
local function creerFond(largeur, hauteur)
	fond.largeur, fond.hauteur = largeur, hauteur
	local illustration = fenetre:CreateTexture(nil, "BACKGROUND", nil, 2)
	illustration:SetPoint("TOPLEFT", fenetre, "TOPLEFT", LARGEUR_BARRE + 7, -21)
	illustration:SetPoint("BOTTOMRIGHT", fenetre, "BOTTOMRIGHT", -2, 2)
	illustration:SetAlpha(ALPHA_ILLUSTRATION)
	illustration:Hide()
	entete.illustration = illustration

	fond.voile = fenetre:CreateTexture(nil, "BACKGROUND", nil, 3)
	ancrerFond(fond.voile, 0, 0, largeur, hauteur)
	fond.voile:SetColorTexture(0, 0, 0, ALPHA_VOILE)
	fond.voile:Hide()

	local couleur = ns.Resoudre("CreateColor")
	if type(couleur) == "function" and type(fond.voile.SetGradient) == "function" then
		local plein, vide = couleur(0, 0, 0, ALPHA_BORD), couleur(0, 0, 0, 0)
		local epaisseurL, epaisseurH = math.min(140, largeur / 3), math.min(110, hauteur / 3)
		local function bord(x, y, l, h, sens, de, vers)
			local texture = fenetre:CreateTexture(nil, "BACKGROUND", nil, 4)
			ancrerFond(texture, x, y, l, h)
			texture:SetColorTexture(1, 1, 1, 1)
			texture:SetGradient(sens, de, vers)
			texture:Hide()
			fond.bords[#fond.bords + 1] = texture
		end
		bord(0, 0, epaisseurL, hauteur, "HORIZONTAL", plein, vide)                      -- gauche
		bord(largeur - epaisseurL, 0, epaisseurL, hauteur, "HORIZONTAL", vide, plein)   -- droite
		bord(0, 0, largeur, epaisseurH, "VERTICAL", vide, plein)                        -- haut
		bord(0, hauteur - epaisseurH, largeur, epaisseurH, "VERTICAL", plein, vide)     -- bas
	end
	ns.fondFenetre = fond -- accès pour les essais à blanc
end

---------------------------------------------------------------------------
-- Fondus : la fenêtre à l'ouverture et à la fermeture, la page qui arrive
---------------------------------------------------------------------------
-- Une animation « Alpha » du jeu sur NOS cadres (la fenêtre, le cadre de chaque page), jamais un
-- SetAlpha : la transparence réelle de nos cadres reste à 1, et une animation arrêtée rend le cadre
-- tel qu'il était. Aucune page ne peut donc rester à demi transparente. On ne touche à aucun cadre
-- d'un autre addon. CreateAnimationGroup : SimpleAnimatableObjectAPIDocumentation.lua:10 ;
-- CreateAnimation("Alpha"), SetFromAlpha, SetToAlpha : Blizzard_HelpPlate/Blizzard_HelpPlate.lua:52-62 ;
-- SetDuration : SimpleAnimAPIDocumentation.lua:308 ; Play, Stop : SimpleAnimGroupAPIDocumentation.lua:276, 359 ;
-- cacher le cadre à la fin (« OnFinished ») : Blizzard_EncounterWarnings/EncounterWarningsView.lua:178.
local DUREE_FONDU = 0.18
local fondus = {}
local fermetureEnCours, sonDeFermeture = false, false

local function creerFondu(cadre, de, vers)
	if type(cadre.CreateAnimationGroup) ~= "function" then return nil end
	local groupe = cadre:CreateAnimationGroup()
	if type(groupe) ~= "table" or type(groupe.CreateAnimation) ~= "function" then return nil end
	local alpha = groupe:CreateAnimation("Alpha")
	if type(alpha) ~= "table" then return nil end
	alpha:SetFromAlpha(de)
	alpha:SetToAlpha(vers)
	alpha:SetDuration(DUREE_FONDU)
	return groupe
end

-- Pas de fondu en combat (la fenêtre peut loger le cadre d'un autre addon), ni si le joueur les a coupés.
local function animer()
	return S.Apparence("animations") and not InCombatLockdown()
end

local function arreterFondus()
	fermetureEnCours = false
	if fondus.ouverture then fondus.ouverture:Stop() end
	if fondus.fermeture then fondus.fermeture:Stop() end
	if pageCourante and pageCourante.fondu then pageCourante.fondu:Stop() end
end

local function marquer(bouton, choisie)
	if choisie then
		bouton.selection:Show()
		bouton.repere:Show()
		bouton.texte:SetTextColor(1, 1, 1)
	else
		bouton.selection:Hide()
		bouton.repere:Hide()
		bouton.texte:SetTextColor(S.OR[1], S.OR[2], S.OR[3])
	end
end

local function montrerPage(page)
	local ancienne = pageCourante
	if ancienne ~= page then quitterPage() end
	-- Un changement de page pendant un fondu : celui de la page quittée est arrêté net.
	if ancienne and ancienne.fondu then ancienne.fondu:Stop() end
	if ancienne and ancienne.cadre then ancienne.cadre:Hide() end
	for _, autre in ipairs(ns.pages) do
		if autre.bouton then marquer(autre.bouton, autre == page) end
	end
	if not page.cadre then
		page.cadre = CreateFrame("Frame", nil, fenetre)
		page.cadre:SetPoint("TOPLEFT", fenetre, "TOPLEFT", LARGEUR_BARRE + MARGES.gauche, -MARGES.haut)
		page.cadre:SetPoint("BOTTOMRIGHT", fenetre, "BOTTOMRIGHT", -MARGES.droite, MARGES.bas)
		if not page.sansFondu then page.fondu = creerFondu(page.cadre, 0, 1) end
		if page.creer then page.creer(page.cadre) end
	end
	page.cadre:Show()
	peindreFond(page)
	rafraichirEntete()
	if page.afficher then page.afficher(page.cadre) end
	pageCourante = page
	ZantDB.fenetre.page = page.id
	-- La page qui arrive apparaît en fondu (fenêtre déjà ouverte : sinon c'est la fenêtre qui fond).
	if ancienne ~= page and page.fondu and fenetre:IsShown() and not fermetureEnCours and animer() then
		page.fondu:Play()
	end
end

-- 1280 x 800, ou moins si l'écran est plus petit.
local function taille()
	local largeur, hauteur = LARGEUR, HAUTEUR
	local ecranL, ecranH = S.Nombre(UIParent:GetWidth()), S.Nombre(UIParent:GetHeight())
	if ecranL and ecranL > 0 then largeur = math.min(largeur, math.floor(ecranL)) end
	if ecranH and ecranH > 0 then hauteur = math.min(hauteur, math.floor(ecranH)) end
	return largeur, hauteur
end

-- Une entrée de la barre latérale : icône, nom, ligne surlignée au survol et à la sélection.
-- Un simple Button sans modèle (rien de sécurisé).
local function creerEntree(page, y)
	local bouton = CreateFrame("Button", nil, fenetre)
	bouton:SetSize(LARGEUR_BARRE - 6, 26)
	bouton:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 8, y)

	local selection = bouton:CreateTexture(nil, "BACKGROUND")
	selection:SetAllPoints(bouton)
	selection:SetTexture(S.SURBRILLANCE)
	selection:SetBlendMode("ADD")
	selection:SetVertexColor(S.OR[1], S.OR[2], S.OR[3], 0.9)
	selection:Hide()

	local repere = bouton:CreateTexture(nil, "ARTWORK")
	repere:SetSize(3, 22)
	repere:SetPoint("LEFT", bouton, "LEFT", 1, 0)
	repere:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 1)
	repere:Hide()

	bouton:SetHighlightTexture(S.SURBRILLANCE, "ADD")

	local icone = bouton:CreateTexture(nil, "ARTWORK")
	icone:SetSize(20, 20)
	icone:SetPoint("LEFT", bouton, "LEFT", 12, 0)
	bouton.iconePosee = S.Icone(icone, page.icone or S.ICONES[page.id])

	local texte = bouton:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	texte:SetPoint("LEFT", icone, "RIGHT", 8, 0)
	texte:SetPoint("RIGHT", bouton, "RIGHT", -4, 0)
	texte:SetJustifyH("LEFT")
	texte:SetWordWrap(false)
	texte:SetText(page.titre)

	bouton:SetScript("OnClick", function()
		if pageCourante ~= page then S.Son("page") end
		montrerPage(page)
	end)
	bouton.selection, bouton.repere, bouton.icone, bouton.texte = selection, repere, icone, texte
	page.bouton = bouton
end

local function creerBarre(hauteur)
	-- Fond de la barre et trait qui la sépare du contenu (l'intérieur du cadre commence à 6, -21 :
	-- Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:531-535).
	local fondBarre = fenetre:CreateTexture(nil, "BACKGROUND", nil, 1)
	fondBarre:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 6, -21)
	fondBarre:SetPoint("BOTTOMRIGHT", fenetre, "BOTTOMLEFT", LARGEUR_BARRE + 6, 2)
	fondBarre:SetColorTexture(0, 0, 0, 0.45)
	local bord = fenetre:CreateTexture(nil, "BACKGROUND", nil, 3)
	bord:SetWidth(1)
	bord:SetPoint("TOPLEFT", fenetre, "TOPLEFT", LARGEUR_BARRE + 6, -21)
	bord:SetPoint("BOTTOMLEFT", fenetre, "BOTTOMLEFT", LARGEUR_BARRE + 6, 2)
	bord:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.3)

	-- En-tête : illustration de classe, portrait, identité.
	local art = fenetre:CreateTexture(nil, "BACKGROUND", nil, 2)
	art:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 6, -21)
	art:SetSize(LARGEUR_BARRE, HAUTEUR_ENTETE + 12)
	art:SetAlpha(0.45)
	entete.art = art
	entete.artPose = S.Couvrir(art, S.Illustrations(), LARGEUR_BARRE, HAUTEUR_ENTETE + 12)

	entete.portrait = fenetre:CreateTexture(nil, "ARTWORK")
	entete.portrait:SetSize(56, 56)
	entete.portrait:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 16, -30)

	local largeurTexte = LARGEUR_BARRE - 76
	entete.largeurTexte = largeurTexte
	local function ligne(police, y)
		local texte = fenetre:CreateFontString(nil, "OVERLAY", police)
		texte:SetPoint("TOPLEFT", entete.portrait, "TOPRIGHT", 8, y)
		texte:SetWidth(largeurTexte)
		texte:SetJustifyH("LEFT")
		texte:SetWordWrap(false)
		return texte
	end
	entete.nom = ligne("GameFontNormalLarge", 0)
	entete.niveau = ligne("GameFontHighlightSmall", -19)
	entete.classe = ligne("GameFontHighlightSmall", -32)
	entete.zone = ligne("GameFontDisableSmall", -45)

	local trait = fenetre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 6, -21 - HAUTEUR_ENTETE - 12)
	trait:SetWidth(LARGEUR_BARRE)
	trait:SetColorTexture(S.OR[1], S.OR[2], S.OR[3], 0.35)

	-- Les pages, groupe par groupe : un petit titre gris, puis une ligne par page.
	local y = -21 - HAUTEUR_ENTETE - 12 - 8
	for _, groupe in ipairs(GROUPES) do
		local premiere = true
		for _, page in ipairs(ns.pages) do
			if groupeDe(page) == groupe.id then
				if premiere then
					local titre = fenetre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
					titre:SetPoint("TOPLEFT", fenetre, "TOPLEFT", 18, y - 4)
					titre:SetText(groupe.titre)
					y = y - 20
					premiere = false
				end
				creerEntree(page, y)
				y = y - 26
			end
		end
		if not premiere then y = y - 8 end
	end
	ns.FENETRE.basBarre = -y -- hauteur occupée par la barre, pour les essais

	local version = fenetre:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	version:SetPoint("BOTTOMLEFT", fenetre, "BOTTOMLEFT", 18, 12)
	version:SetText("zant " .. ns.VERSION)

	-- Fond illustré de la zone de contenu, assombri pour que les textes restent lisibles.
	creerFond(ns.FENETRE.largeur - LARGEUR_BARRE - 9, hauteur - 23)
	peindreFond(nil)
end

-- Ferme la fenêtre : en fondu si c'est permis, sinon d'un coup. Demandée une seconde fois pendant
-- le fondu, elle se ferme tout de suite.
local function fermerFenetre()
	if not fenetre:IsShown() then return end
	if fermetureEnCours then
		arreterFondus()
		fenetre:Hide()
		return
	end
	S.Son("fermer")
	sonDeFermeture = true
	if fondus.fermeture and animer() then
		if fondus.ouverture then fondus.ouverture:Stop() end
		fermetureEnCours = true
		fondus.fermeture:Play()
	else
		fenetre:Hide()
	end
end

-- Ce qui est relu chaque fois que la fenêtre apparaît.
local function rafraichirOuverture()
	peindreFond(pageCourante)
	rafraichirEntete()
	if pageCourante and pageCourante.afficher then pageCourante.afficher(pageCourante.cadre) end
end

-- Un réglage d'apparence vient de changer (S.ReglerApparence).
surApparence = function(cle)
	if not fenetre then return end
	if cle == "fond" then
		peindreFond(pageCourante)
	elseif cle == "animations" and not S.Apparence("animations") then
		local fermait = fermetureEnCours
		arreterFondus()
		if fermait then fenetre:Hide() end
	end
end

-- Le combat commence : plus aucun fondu en cours (une fermeture entamée est finie tout de suite).
ns.Ecouter("PLAYER_REGEN_DISABLED", function()
	if not fenetre then return end
	local fermait = fermetureEnCours
	arreterFondus()
	if fermait then fenetre:Hide() end
end)

-- Changement de zone, fenêtre ouverte : le nom de la zone et le fond « selon la zone » suivent.
ns.Ecouter("ZONE_CHANGED_NEW_AREA", function()
	if not fenetre or not fenetre:IsShown() then return end
	peindreFond(pageCourante)
	rafraichirEntete()
end)

local function creerFenetre()
	local largeur, hauteur = taille()
	ns.FENETRE.largeur, ns.FENETRE.hauteur = largeur, hauteur

	fenetre = CreateFrame("Frame", "ZantFenetre", UIParent, "DefaultPanelTemplate")
	fenetre:SetSize(largeur, hauteur)
	fenetre:SetFrameStrata("MEDIUM")
	fenetre:SetToplevel(true)
	fenetre:SetClampedToScreen(true)
	fenetre:Hide()

	local memoire = ZantDB.fenetre
	if memoire.point then
		fenetre:SetPoint(memoire.point, UIParent, memoire.pointRelatif, memoire.x, memoire.y)
	else
		fenetre:SetPoint("CENTER")
	end

	-- Titre : le modèle fournit TitleContainer.TitleText ; on vérifie qu'il est là.
	local titre = fenetre.TitleContainer and fenetre.TitleContainer.TitleText
	-- Le titre affiché, choisi par Virgile ; l'addon, son dossier et sa commande restent « zant ».
	if titre then titre:SetText(S.TITRE_FENETRE) end

	local fermer = CreateFrame("Button", nil, fenetre, "UIPanelCloseButtonDefaultAnchors")
	fermer:SetScript("OnClick", fermerFenetre)

	-- Déplacement à la souris ; la position est gardée par zant, pas par le jeu.
	fenetre:SetMovable(true)
	fenetre:EnableMouse(true)
	fenetre:RegisterForDrag("LeftButton")
	fenetre:SetScript("OnDragStart", function(self) self:StartMoving() end)
	fenetre:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
		local point, _, pointRelatif, x, y = self:GetPoint(1)
		memoire.point, memoire.pointRelatif, memoire.x, memoire.y = point, pointRelatif, x, y
	end)

	-- Échap ferme la fenêtre.
	table.insert(UISpecialFrames, "ZantFenetre")

	creerBarre(hauteur)
	ns.entete = entete -- accès pour les essais à blanc

	-- Les deux fondus de la fenêtre. À la fin de celui de fermeture, la fenêtre est cachée.
	fondus.ouverture = creerFondu(fenetre, 0, 1)
	fondus.fermeture = creerFondu(fenetre, 1, 0)
	if fondus.fermeture then
		fondus.fermeture:SetScript("OnFinished", function()
			if not fermetureEnCours then return end
			fermetureEnCours = false
			fenetre:Hide()
		end)
	end
	ns.fondusFenetre = fondus -- accès pour les essais à blanc

	-- Cachée, quelle qu'en soit la cause (bouton, commande, Échap, fin du fondu) : plus aucun fondu
	-- en cours, et la page est prévenue. Échap cache la fenêtre d'un coup : le son de fermeture est
	-- joué ici s'il ne l'a pas déjà été. IsShown reste vrai quand c'est toute l'interface qui est
	-- cachée (Alt+Z, mode cinéma) : pas de son dans ce cas.
	fenetre:SetScript("OnHide", function()
		arreterFondus()
		if not sonDeFermeture and not fenetre:IsShown() then S.Son("fermer") end
		sonDeFermeture = false
		quitterPage()
	end)
	fenetre:SetScript("OnShow", rafraichirOuverture)
end

function ns.BasculerFenetre()
	if not fenetre then creerFenetre() end
	if fenetre:IsShown() then
		if fermetureEnCours then
			-- Rouverte pendant le fondu de fermeture : on l'annule. La page n'a pas été quittée.
			arreterFondus()
			sonDeFermeture = false
			S.Son("ouvrir")
			rafraichirOuverture()
			return
		end
		fermerFenetre()
		return
	end
	arreterFondus()
	sonDeFermeture = false
	if not pageCourante then
		local choisie = ns.pages[1]
		for _, page in ipairs(ns.pages) do
			if page.id == ZantDB.fenetre.page then choisie = page end
		end
		if choisie then montrerPage(choisie) end
	end
	fenetre:Show()
	S.Son("ouvrir")
	if fondus.ouverture and animer() then fondus.ouverture:Play() end
end
