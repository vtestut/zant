-- zant, module Émotes proposées : quand il se passe quelque chose, une petite fenêtre illustrée
-- propose jusqu'à quatre émotes pendant quelques secondes, chacune sur son bouton. Un clic sur
-- un bouton envoie cette émote-là et ferme ; la croix, un clic droit ou le temps ferment sans
-- rien envoyer.
-- Règle absolue : zant n'envoie jamais une émote sans clic (un seul appel, dans `E.Envoyer`,
-- appelé par `repondre` ici et par la fenêtre d'émotes, EmotesFenetre.lua, sur un clic ou Entrée).
-- La fenêtre et ses boutons sont ordinaires (non sécurisés), parentés à UIParent : ils peuvent
-- s'afficher en combat.
-- Les règles (catalogue, réserves, tirage, anti-répétition, textes) sont dans EmotesRegles.lua.
local _, ns = ...

local R = ns.EmotesRegles
local S = ns.Style
local E = {}
ns.Emotes = E

local ID = "emotes"
local DELAI_RESURRECTION = 120 -- secondes entre la proposition de résurrection et le retour à la vie
local FONDU = 0.25             -- secondes d'apparition
local SILENCE_ARRIVEE = 5      -- secondes après un écran de chargement sans proposition de groupe ni de repos

local reglages
local fenetre
local courante          -- proposition affichée, ou nil
local generation = 0    -- change à chaque affichage ou fermeture : un vieux minuteur ne ferme rien
local memoire = R.NouvelleMemoire() -- anti-répétition, pause, derniers tirages
local debut, duree = 0, R.DUREE_DEFAUT -- heure et durée de l'affichage en cours (barre de temps)
local fonduDepuis       -- heure de début du fondu, ou nil s'il est fini
-- Une proposition qui en remplace une autre sous la souris : pendant ce court délai un clic sur
-- une émote ne compte pas, pour ne pas envoyer une émote que Virgile n'a pas eu le temps de lire.
local DELAI_REMPLACEMENT = 0.5
local remplaceeA        -- heure du dernier remplacement d'une proposition affichée, ou nil
local silenceJusqua = 0 -- heure avant laquelle le groupe et le repos sont relevés sans rien proposer

-- Une valeur secrète ne se compare pas et ne se concatène pas : on la teste avant tout usage.
local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

-- La valeur si c'est une chaîne lisible et non vide, sinon nil.
local function chaine(valeur)
	if secret(valeur) or type(valeur) ~= "string" or valeur == "" then return nil end
	return valeur
end

local function nombre(valeur)
	if secret(valeur) or type(valeur) ~= "number" then return nil end
	return valeur
end

function E.Reglages()
	if not reglages or ZantDB[ID] ~= reglages then
		reglages = ns.Reglages(ID, {
			duree = R.DUREE_DEFAUT, pause = R.PAUSE_DEFAUT, ton = R.TON_DEFAUT, declencheurs = R.Defauts(), position = {},
		})
		-- Déclencheurs retirés depuis (« mort ») : leur réglage enregistré est enlevé.
		R.Nettoyer(reglages.declencheurs)
	end
	return reglages
end

-- Un mort ou un fantôme ne peut pas faire d'émote. Si le jeu cache l'état (valeur secrète),
-- on ne sait pas : on laisse proposer.
local function emotePossible()
	local mort = UnitIsDeadOrGhost("player")
	if secret(mort) then return true end
	return R.EmotePossible(mort and true or false)
end

---------------------------------------------------------------------------
-- Les émotes que ce client connaît, et leur commande dans sa langue
---------------------------------------------------------------------------
-- Le jeu n'accepte la commande d'une émote que si EMOTE<n>_TOKEN et EMOTE<n>_CMD1 existent tous
-- les deux (Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:836-851 ; MAXEMOTEINDEX :
-- Mainline/ChatEmoteConstants.lua:323). On fait le même test : une émote de nos réserves que ce
-- client n'a pas n'est jamais montrée. Si la liste du jeu est illisible, on ne filtre rien.
local commandes -- nil : pas encore lu ; false : illisible ; sinon { [jeton] = "/commande" }

local function emotesDuJeu()
	if commandes ~= nil then return commandes end
	commandes = false
	local maximum = nombre(ns.Resoudre("MAXEMOTEINDEX"))
	if not maximum then return commandes end
	local trouvees, combien = {}, 0
	for i = 1, maximum do
		local jeton = chaine(ns.Resoudre("EMOTE" .. i .. "_TOKEN"))
		local commande = chaine(ns.Resoudre("EMOTE" .. i .. "_CMD1"))
		if jeton and commande and not trouvees[jeton] then
			trouvees[jeton] = commande
			combien = combien + 1
		end
	end
	if combien > 0 then commandes = trouvees end
	return commandes
end

local function disponible(jeton)
	local connues = emotesDuJeu()
	return not connues or connues[jeton] ~= nil
end

-- Pour la fenêtre d'émotes : le même filtre, et la commande dans la langue du client (ou nil).
E.Disponible = disponible
function E.CommandeDuJeu(jeton)
	local connues = emotesDuJeu()
	return connues and connues[jeton] or nil
end

-- Ce dont le tirage a besoin. `E.hasard` : remplaçable par les essais à blanc.
local function outils()
	return { hasard = E.hasard, disponible = disponible }
end

---------------------------------------------------------------------------
-- L'apparence : que des fichiers du jeu, chacun cité dans le code Blizzard de ce client
---------------------------------------------------------------------------
local ICONES = "Interface\\Icons\\"
local DECOR = {
	BORD = "Interface\\Tooltips\\UI-Tooltip-Border",                   -- Blizzard_SharedXML/Backdrop.lua:134
	FOND = "Interface\\DialogFrame\\UI-DialogBox-Background-Dark",     -- Blizzard_SharedXML/Backdrop.lua:28
	FOND_UNI = "Interface\\Tooltips\\UI-Tooltip-Background",           -- Blizzard_SharedXML/Backdrop.lua:108
	SURVOL = "Interface\\Buttons\\UI-Panel-Button-Highlight",          -- Blizzard_SharedXML/SharedBasicControls.xml:18
}

-- Une illustration par famille de situation (l'identifiant du déclencheur). Quand la proposition
-- vise un joueur que le jeu laisse voir (cible, survol, groupe), son portrait la remplace.
-- Les entrées prises dans ns.Style.ICONES y sont citées (Fenetre.lua).
local GROUPE = { ICONES .. "INV_SideTab_GroupFinder_c60" }             -- Blizzard_GroupFinder_VanillaStyle/Mainline/Blizzard_LFGVanilla_ParentFrame.xml:97
local ILLUSTRATIONS = {
	niveau = { ICONES .. "XP_Icon" },                                  -- Blizzard_AdventureMap/AM_QuestDialog.lua:113
	emote = { ICONES .. "UI_Chat" },                                   -- Blizzard_GamepadActionBars/TargetActionBars/ShortcutsActionBar.lua:84
	resurrection = { ICONES .. "spell_holy_guardianspirit" },          -- Blizzard_FrameXML/GhostFrame.xml:19
	boss = { "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8" },    -- Blizzard_ChatFrameBase/Shared/ChatFrameConstants.lua:38
	echange = { ICONES .. "INV_Misc_Coin_17" },                        -- Blizzard_GroupFinder/Shared/LFGFrame.lua:460
	niveauGroupe = GROUPE,
	buff = { ICONES .. "spell_holy_surgeoflight" },                    -- Blizzard_GlueXML/Mainline/CharacterSelect.lua:1163
	groupeRejoint = GROUPE,
	groupeArrivee = GROUPE,
	groupeDepart = GROUPE,
	duel = S.ICONES.durabilite,
	hautFait = { ICONES .. "Achievement_General_StayClassy" },         -- Blizzard_Communities/CommunitiesFrame.lua:1439
	butin = S.ICONES.butin,
	butinGroupe = S.ICONES.butin,
	metier = S.ICONES.branchements,
	repos = S.ICONES.session,
	quete = S.ICONES.quetes,
	essai = { ICONES .. "UI_Chat" },
}
E.ILLUSTRATIONS = ILLUSTRATIONS -- pour les essais

-- Couleurs (r, v, b) : fond et liseré de la fenêtre, des boutons d'émote (vert) et de la croix
-- (rouge). Les mêmes tons que l'interrupteur commun de la fenêtre zant.
local TONS = {
	fenetre = { fond = { 0.07, 0.06, 0.04 }, bord = { 1, 0.82, 0 } },
	emote = { fond = { 0.04, 0.21, 0.06 }, bord = { 1, 0.82, 0 }, texte = { 1, 0.82, 0 } },
	fermer = { fond = { 0.27, 0.05, 0.04 }, bord = { 0.85, 0.62, 0.25 }, texte = { 0.95, 0.62, 0.55 } },
}

-- Un cadre bordé : la bordure des infobulles du jeu teintée (modèle « BackdropTemplate »,
-- Blizzard_SharedXML/Backdrop.xml:5 ; SetBackdrop, SetBackdropColor et SetBackdropBorderColor :
-- Backdrop.lua:336, 406 et 429), demandé seulement s'il existe. Sinon un fond uni à liseré.
-- `nom` (facultatif) : nom global du cadre, pour UISpecialFrames (fenêtre d'émotes).
local function creerCadreBorde(sorte, parent, ton, fichierFond, alpha, nom)
	local avecBord = type(ns.Resoudre("BackdropTemplateMixin")) == "table"
	local cadre = CreateFrame(sorte, nom, parent, avecBord and "BackdropTemplate" or nil)
	local fond, bord = ton.fond, ton.bord
	if avecBord and type(cadre.SetBackdrop) == "function" and type(cadre.SetBackdropColor) == "function"
		and type(cadre.SetBackdropBorderColor) == "function" then
		cadre:SetBackdrop({
			bgFile = fichierFond, edgeFile = DECOR.BORD, tile = true, tileEdge = true, tileSize = 32, edgeSize = 14,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		if fichierFond == DECOR.FOND_UNI then
			cadre:SetBackdropColor(fond[1], fond[2], fond[3], alpha)
		else
			cadre:SetBackdropColor(1, 1, 1, alpha)
		end
		cadre:SetBackdropBorderColor(bord[1], bord[2], bord[3], 1)
	else
		local lisere = cadre:CreateTexture(nil, "BACKGROUND", nil, -1)
		lisere:SetAllPoints(cadre)
		lisere:SetColorTexture(bord[1] * 0.6, bord[2] * 0.6, bord[3] * 0.6, 1)
		local uni = cadre:CreateTexture(nil, "BACKGROUND")
		uni:SetPoint("TOPLEFT", cadre, "TOPLEFT", 1, -1)
		uni:SetPoint("BOTTOMRIGHT", cadre, "BOTTOMRIGHT", -1, 1)
		uni:SetColorTexture(fond[1], fond[2], fond[3], alpha)
	end
	return cadre
end

-- L'infobulle du jeu (GameTooltip, employé de la même façon par PageReglages.lua) : facultative.
local function montrerInfobulle(cadre, titre, ligne)
	local infobulle = ns.Resoudre("GameTooltip")
	if type(infobulle) ~= "table" or not titre then return end
	infobulle:SetOwner(cadre, "ANCHOR_RIGHT")
	infobulle:SetText(titre)
	if ligne then infobulle:AddLine(ligne, 1, 1, 1, true) end
	infobulle:Show()
end

local function cacherInfobulle()
	local infobulle = ns.Resoudre("GameTooltip")
	if type(infobulle) == "table" then infobulle:Hide() end
end

-- Un vrai bouton : plaque colorée à liseré doré, texte en police du jeu, lueur au survol.
-- `bouton.libelle` est son texte ; `bouton.infobulle` (une fonction) rend le titre et la ligne
-- de l'infobulle montrée au survol.
local function creerBouton(parent, largeur, hauteur, police, ton, surClic)
	local bouton = creerCadreBorde("Button", parent, ton, DECOR.FOND_UNI, 0.95)
	bouton:SetSize(largeur, hauteur)
	bouton.libelle = bouton:CreateFontString(nil, "OVERLAY", police)
	bouton.libelle:SetPoint("LEFT", bouton, "LEFT", 4, 0)
	bouton.libelle:SetPoint("RIGHT", bouton, "RIGHT", -4, 0)
	bouton.libelle:SetJustifyH("CENTER")
	bouton.libelle:SetWordWrap(false)
	bouton.libelle:SetTextColor(ton.texte[1], ton.texte[2], ton.texte[3])
	local survol = bouton:CreateTexture(nil, "HIGHLIGHT")
	survol:SetPoint("TOPLEFT", bouton, "TOPLEFT", 2, -2)
	survol:SetPoint("BOTTOMRIGHT", bouton, "BOTTOMRIGHT", -2, 2)
	survol:SetTexture(DECOR.SURVOL)
	survol:SetTexCoord(0, 0.625, 0, 0.6875)
	survol:SetBlendMode("ADD")
	bouton:RegisterForClicks("LeftButtonUp")
	bouton:SetScript("OnClick", surClic)
	bouton:SetScript("OnEnter", function(self)
		if self.infobulle then montrerInfobulle(self, self.infobulle()) end
	end)
	bouton:SetScript("OnLeave", cacherInfobulle)
	return bouton
end

-- La même finition pour la fenêtre d'émotes (EmotesFenetre.lua).
E.DECOR, E.TONS = DECOR, TONS
E.CreerCadreBorde, E.CreerBouton, E.CacherInfobulle = creerCadreBorde, creerBouton, cacherInfobulle
E.MontrerInfobulle = montrerInfobulle

-- L'unité par laquelle le jeu laisse voir ce joueur en ce moment, ou nil. Un nom secret (en
-- combat) ne se compare pas : l'unité est alors ignorée. « NPC » : le partenaire d'échange
-- (TradeFrame.lua:77), tant que l'échange est ouvert.
local UNITES_VISIBLES = { "target", "mouseover", "NPC", "party1", "party2", "party3", "party4" }

local function uniteDe(nom)
	local court = nom:match("^([^%-]+)") -- sans le royaume
	for _, unite in ipairs(UNITES_VISIBLES) do
		local existe = UnitExists(unite)
		if not secret(existe) and existe then
			local sonNom = chaine((UnitName(unite)))
			if sonNom and (sonNom == nom or sonNom == court) then return unite end
		end
	end
	return nil
end

-- Pose l'illustration : le portrait du joueur visé s'il est accessible
-- (SetPortraitTexture : UnitDocumentation.lua:572), sinon l'image de la famille, sinon le point
-- d'interrogation du jeu (ns.Style.Icone). Renvoie ce qui a été posé (« portrait:<unité> » ou le fichier).
local function illustrer(image, proposition)
	if proposition.cible and type(ns.Resoudre("SetPortraitTexture")) == "function" then
		local unite = uniteDe(proposition.cible)
		if unite then
			S.Appeler("SetPortraitTexture", image, unite)
			image:SetTexCoord(0, 1, 0, 1)
			return "portrait:" .. unite
		end
	end
	local pose = S.Icone(image, ILLUSTRATIONS[proposition.id] or {})
	-- Les icônes carrées du jeu ont un bord gris : on le rogne.
	if type(pose) == "string" and pose:sub(1, #ICONES):lower() == ICONES:lower() then
		image:SetTexCoord(0.07, 0.93, 0.07, 0.93)
	end
	return pose
end

---------------------------------------------------------------------------
-- La petite fenêtre
---------------------------------------------------------------------------
-- Seul envoi d'émote de tout zant. Appelé uniquement en réponse à un clic de Virgile (ou à la
-- touche Entrée dans la fenêtre d'émotes). `cible` : un nom lisible (jamais une valeur secrète :
-- PerformEmote les refuse, « SecretArguments = AllowedWhenUntainted », ChatInfoDocumentation.lua:454),
-- ou nil : le jeu vise alors la cible courante, comme son propre menu d'émotes
-- (Blizzard_ChatFrameBase/Mainline/ChatFrameMenuButton.lua:98).
-- La valeur renvoyée n'est pas exploitée : la doc dit « success », le code de Blizzard la nomme
-- « restricted » (ChatFrameEditBox.lua:277).
function E.Envoyer(jeton, cible)
	local retour = C_ChatInfo.PerformEmote(jeton, cible)
	ns.Debug("émote " .. jeton .. " envoyée" .. (cible and (" à " .. cible) or "") .. ", retour du jeu : " .. tostring(retour))
	return retour
end

-- Seul envoi d'une phrase d'émote (« /e lève son verre ») de tout zant, pour les émotes
-- personnalisées, toujours sur un clic de Virgile. Le chat du jeu fait de même pour « /e »
-- (C_ChatInfo.SendChatMessage(texte, type) : Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:319 ;
-- type « EMOTE » : ChatInfoDocumentation.lua:564-575). `phrase` : déjà nettoyée (R.NettoyerPhrase).
-- Facultative : absente sur ce client, rien ne part et le mode debug le dit.
function E.EnvoyerPhrase(phrase)
	local envoyer = ns.Resoudre("C_ChatInfo.SendChatMessage")
	if type(envoyer) ~= "function" then
		ns.Debug("phrase d'émote non envoyée : C_ChatInfo.SendChatMessage absente")
		return false
	end
	envoyer(phrase, "EMOTE")
	ns.Debug("phrase d'émote envoyée : " .. phrase)
	return true
end

function E.Fermer()
	courante = nil
	generation = generation + 1
	if fenetre then fenetre:Hide() end
	cacherInfobulle()
end

-- La réponse de Virgile. `indice` : le rang du bouton d'émote cliqué, ou nil pour fermer sans
-- rien envoyer (croix, clic droit). Dans les deux cas la fenêtre se ferme tout de suite.
local function repondre(indice)
	if not indice then
		E.Fermer()
		return
	end
	-- Un clic sur une émote juste après un remplacement visait la proposition d'avant : on
	-- l'ignore, la fenêtre reste. Fermer marche toujours.
	if remplaceeA and GetTime() - remplaceeA < DELAI_REMPLACEMENT then return end
	local proposition = courante
	local choix = proposition and proposition.choix[indice]
	if not choix then return end
	E.Fermer()
	E.Envoyer(choix.jeton, proposition.cible)
end

-- À chaque image tant que la fenêtre est affichée : le fondu d'apparition et la barre de temps.
-- La fermeture elle-même reste au minuteur de E.Afficher.
local function animer(self)
	local maintenant = GetTime()
	if fonduDepuis then
		local part = (maintenant - fonduDepuis) / FONDU
		if part >= 1 then
			fonduDepuis = nil
			self:SetAlpha(1)
		else
			self:SetAlpha(math.max(part, 0))
		end
	end
	self.barre:SetValue(math.max(0, math.min(1, 1 - (maintenant - debut) / duree)))
end

local LARGEUR_BOUTON, ECART_BOUTONS, GAUCHE_TEXTE = 98, 6, 94

local function creerFenetre()
	fenetre = creerCadreBorde("Frame", UIParent, TONS.fenetre, DECOR.FOND, 0.96)
	fenetre:SetSize(GAUCHE_TEXTE + R.MAX_CHOIX * LARGEUR_BOUTON + (R.MAX_CHOIX - 1) * ECART_BOUTONS + 16, 112)
	fenetre:SetFrameStrata("HIGH")
	fenetre:SetClampedToScreen(true)
	fenetre:Hide()

	local position = E.Reglages().position
	if position.point then
		fenetre:SetPoint(position.point, UIParent, position.pointRelatif, position.x, position.y)
	else
		fenetre:SetPoint("CENTER", UIParent, "CENTER", 0, -160)
	end

	-- L'illustration, à gauche, dans son cadre doré.
	local or_ = S.OR
	local lisere = fenetre:CreateTexture(nil, "BORDER")
	lisere:SetSize(68, 68)
	lisere:SetPoint("LEFT", fenetre, "LEFT", 14, 2)
	lisere:SetColorTexture(or_[1] * 0.7, or_[2] * 0.7, or_[3] * 0.7, 1)
	local socle = fenetre:CreateTexture(nil, "ARTWORK")
	socle:SetPoint("TOPLEFT", lisere, "TOPLEFT", 2, -2)
	socle:SetPoint("BOTTOMRIGHT", lisere, "BOTTOMRIGHT", -2, 2)
	socle:SetColorTexture(0, 0, 0, 1)
	fenetre.image = fenetre:CreateTexture(nil, "ARTWORK", nil, 1)
	fenetre.image:SetAllPoints(socle)

	-- La croix, en haut à droite : fermer sans rien envoyer.
	fenetre.non = creerBouton(fenetre, 22, 20, "GameFontNormalSmall", TONS.fermer, function() repondre(nil) end)
	fenetre.non:SetPoint("TOPRIGHT", fenetre, "TOPRIGHT", -9, -9)
	fenetre.non.libelle:SetText("X")
	fenetre.non.infobulle = function() return "Non merci", "Fermer sans rien envoyer. Un clic droit sur la fenêtre fait la même chose." end

	-- Ce qui vient de se passer, un trait doré, puis la question.
	fenetre.titre = fenetre:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	fenetre.titre:SetPoint("TOPLEFT", fenetre, "TOPLEFT", GAUCHE_TEXTE, -13)
	fenetre.titre:SetPoint("RIGHT", fenetre.non, "LEFT", -8, 0)
	fenetre.titre:SetJustifyH("LEFT")
	fenetre.titre:SetWordWrap(false)
	local trait = fenetre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", fenetre, "TOPLEFT", GAUCHE_TEXTE, -32)
	trait:SetPoint("RIGHT", fenetre, "RIGHT", -14, 0)
	trait:SetColorTexture(or_[1], or_[2], or_[3], 0.35)
	fenetre.phrase = fenetre:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
	fenetre.phrase:SetPoint("TOPLEFT", fenetre, "TOPLEFT", GAUCHE_TEXTE, -40)
	fenetre.phrase:SetPoint("RIGHT", fenetre, "RIGHT", -14, 0)
	fenetre.phrase:SetJustifyH("LEFT")
	fenetre.phrase:SetWordWrap(false)

	-- Les émotes proposées : un bouton chacune, côte à côte. Au survol, la commande qui partira.
	fenetre.boutons = {}
	for i = 1, R.MAX_CHOIX do
		local bouton = creerBouton(fenetre, LARGEUR_BOUTON, 24, "GameFontNormalSmall", TONS.emote, function() repondre(i) end)
		bouton:SetPoint("BOTTOMLEFT", fenetre, "BOTTOMLEFT", GAUCHE_TEXTE + (i - 1) * (LARGEUR_BOUTON + ECART_BOUTONS), 16)
		bouton.infobulle = function()
			local choix = courante and courante.choix[i]
			if not choix then return nil end
			local connues = emotesDuJeu()
			return choix.libelle, R.Commande(choix.jeton, courante.cible, connues and connues[choix.jeton] or nil)
		end
		fenetre.boutons[i] = bouton
	end

	-- La barre de temps : elle se vide jusqu'à la disparition automatique.
	-- StatusBar et ses méthodes : SimpleStatusBarAPIDocumentation.lua:229-355.
	fenetre.barre = CreateFrame("StatusBar", nil, fenetre)
	fenetre.barre:SetHeight(3)
	fenetre.barre:SetPoint("BOTTOMLEFT", fenetre, "BOTTOMLEFT", 6, 6)
	fenetre.barre:SetPoint("BOTTOMRIGHT", fenetre, "BOTTOMRIGHT", -6, 6)
	fenetre.barre:SetStatusBarTexture(S.TEXTURE_BARRE)
	fenetre.barre:SetStatusBarColor(or_[1], or_[2], or_[3], 0.8)
	fenetre.barre:SetMinMaxValues(0, 1)
	fenetre.barre:SetValue(1)
	fenetre:SetScript("OnUpdate", animer)

	-- Déplacement à la souris ; la position est gardée par zant, pas par le jeu.
	-- Un clic droit sur la fenêtre ferme sans rien envoyer, comme avant.
	fenetre:EnableMouse(true)
	fenetre:SetMovable(true)
	fenetre:RegisterForDrag("LeftButton")
	fenetre:SetScript("OnDragStart", function(self) self:StartMoving() end)
	fenetre:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
		local memo = E.Reglages().position
		local point, _, pointRelatif, x, y = self:GetPoint(1)
		memo.point, memo.pointRelatif, memo.x, memo.y = point, pointRelatif, x, y
	end)
	fenetre:SetScript("OnMouseUp", function(_, boutonSouris)
		if boutonSouris == "RightButton" then repondre(nil) end
	end)
end

-- Affiche une proposition ; elle remplace celle qui était là.
function E.Afficher(proposition)
	if not fenetre then creerFenetre() end
	remplaceeA = (courante ~= nil and fenetre:IsShown()) and GetTime() or nil
	courante = proposition
	generation = generation + 1
	local maGeneration = generation

	local titre, detail = R.Titre(proposition)
	-- « | » ouvre un code de couleur dans un texte du jeu : on le double pour l'afficher tel quel.
	if detail then titre = titre .. "  |cffb0b0b0" .. detail:gsub("|", "||") .. "|r" end
	fenetre.titre:SetText(titre)
	fenetre.phrase:SetText(R.Phrase(proposition))
	for i, bouton in ipairs(fenetre.boutons) do
		local choix = proposition.choix[i]
		if choix then
			bouton.libelle:SetText(choix.libelle)
			bouton:Show()
		else
			bouton:Hide()
		end
	end
	fenetre.illustration = illustrer(fenetre.image, proposition)
	cacherInfobulle()

	debut, duree = GetTime(), R.Duree(E.Reglages().duree)
	fenetre.barre:SetValue(1)
	-- Fondu seulement à l'apparition : une proposition qui en remplace une autre reste nette.
	if fenetre:IsShown() then
		fonduDepuis = nil
		fenetre:SetAlpha(1)
	else
		fonduDepuis = debut
		fenetre:SetAlpha(0)
	end
	fenetre:Show()
	ns.Debug("émotes proposées : " .. R.Texte(proposition))
	C_Timer.After(duree, function()
		if generation == maGeneration then E.Fermer() end
	end)
end

-- Pour la page et les essais à blanc.
function E.Fenetre() return fenetre end
function E.Courante() return courante end
function E.Animer() if fenetre then animer(fenetre) end end
function E.OublierEmotesDuJeu() commandes = nil end

-- Point d'entrée des déclencheurs. Renvoie true si la fenêtre a été affichée.
-- `jeton` (facultatif) : l'émote à montrer en premier, à la place de celle de la réserve.
function E.Proposer(id, cible, detail, jeton)
	if not ns.Actif(ID) then return false end
	if not emotePossible() then
		ns.Debug("émote « " .. id .. " » non proposée : personnage mort ou fantôme")
		return false
	end
	local proposition, raison = R.Choisir(E.Reglages(), memoire, GetTime(), { id = id, cible = cible, detail = detail, jeton = jeton }, outils())
	if not proposition then
		ns.Debug("émote « " .. id .. " » non proposée : " .. raison)
		return false
	end
	E.Afficher(proposition)
	return true
end

-- Proposition d'essai (page « Émotes » et /zant emote) : les boutons envoient vraiment.
function E.Essayer(jeton)
	if not ns.Actif(ID) then
		ns.Dire("émotes proposées : le module est désactivé.")
		return false
	end
	if not emotePossible() then
		ns.Dire("émotes proposées : impossible quand le personnage est mort.")
		return false
	end
	jeton = strtrim(jeton or ""):upper()
	if jeton == "" then
		jeton = nil
	elseif not R.JetonConnu(jeton) or not disponible(jeton) then
		ns.Dire("émote d'essai inconnue : " .. jeton .. ". Exemples : cheer, thank, dance.")
		return false
	end
	E.Afficher(R.Essai(memoire, E.Reglages().ton, jeton, outils()))
	return true
end

---------------------------------------------------------------------------
-- Déclencheurs. Chaque écouteur commence par ns.Actif : un module coupé reste abonné.
---------------------------------------------------------------------------

-- Niveau gagné.
ns.Ecouter("PLAYER_LEVEL_UP", function(niveau)
	if not ns.Actif(ID) then return end
	niveau = nombre(niveau)
	E.Proposer("niveau", nil, niveau and ("niveau " .. niveau) or nil)
end)

-- Mort : plus aucune proposition (un mort ne peut pas faire d'émote), et celle qui était
-- affichée est fermée, puisqu'elle ne peut plus être envoyée.
ns.Ecouter("PLAYER_DEAD", function()
	if not ns.Actif(ID) then return end
	E.Fermer()
end)

-- Boss vaincu : `success` vaut 1.
ns.Ecouter("ENCOUNTER_END", function(_, nom, _, _, succes)
	if not ns.Actif(ID) then return end
	if nombre(succes) ~= 1 then return end
	E.Proposer("boss", nil, chaine(nom))
end)

-- Un autre joueur me fait une émote. Payload : texte (1), auteur (2), GUID de l'auteur (12).
-- Texte, auteur et GUID sont secrets sous restriction de messagerie : on abandonne alors.
ns.Ecouter("CHAT_MSG_TEXT_EMOTE", function(texte, auteur, _, _, _, _, _, _, _, _, _, guid)
	if not ns.Actif(ID) then return end
	texte, auteur, guid = chaine(texte), chaine(auteur), chaine(guid)
	if not (texte and auteur and guid) then return end
	local moi = chaine(UnitGUID("player"))
	if not moi or guid == moi then return end
	if not guid:find("^Player%-") then return end
	local jeton = R.Reponse(texte)
	if not jeton then return end
	E.Proposer("emote", auteur, nil, jeton)
end)

-- Résurrection : on retient qui la propose, on remercie une fois revenu à la vie.
local resurrecteur -- { nom = , heure = }

ns.Ecouter("RESURRECT_REQUEST", function(nom)
	if not ns.Actif(ID) then return end
	nom = chaine(nom)
	resurrecteur = nom and { nom = nom, heure = GetTime() } or nil
end)

local function verifierVie()
	if not ns.Actif(ID) or not resurrecteur then return end
	local mort = UnitIsDeadOrGhost("player")
	if secret(mort) or mort then return end
	local qui = resurrecteur
	resurrecteur = nil
	if GetTime() - qui.heure < DELAI_RESURRECTION then E.Proposer("resurrection", qui.nom) end
end

-- PLAYER_ALIVE part aussi quand on libère son esprit (on est alors fantôme : commentaire de
-- Blizzard_NewPlayerExperience/Blizzard_TutorialTutorials.lua:3099) ; PLAYER_UNGHOST quand le
-- fantôme reprend vie. D'où le test UnitIsDeadOrGhost : fantôme, on attend l'événement suivant.
-- L'état « mort » est lu à l'image suivante : au moment de l'événement il n'est pas encore à jour.
ns.Ecouter("PLAYER_ALIVE", function() C_Timer.After(0, verifierVie) end)
ns.Ecouter("PLAYER_UNGHOST", function() C_Timer.After(0, verifierVie) end)

-- Échange terminé : le partenaire est l'unité « NPC » (TradeFrame.lua:77) ; la réussite est le
-- message d'information ERR_TRADE_COMPLETE (texte du client, donc indépendant de la langue).
local partenaire

ns.Ecouter("TRADE_SHOW", function()
	if not ns.Actif(ID) then return end
	partenaire = chaine((UnitName("NPC")))
end)

ns.Ecouter("UI_INFO_MESSAGE", function(_, message)
	if not ns.Actif(ID) or not partenaire then return end
	message = chaine(message)
	local fini = chaine(ERR_TRADE_COMPLETE)
	if not (message and fini) or message ~= fini then return end
	local qui = partenaire
	partenaire = nil
	E.Proposer("echange", qui)
end)

---------------------------------------------------------------------------
-- Le groupe (pas le raid) : arrivées, départs, niveaux gagnés.
-- Même lecture que la Chronique : à GROUP_ROSTER_UPDATE (PartyInfoDocumentation.lua:680), les
-- unités « party1 » à « party4 » (UnitName("party"..i) : Blizzard_GroupFinder/Shared/LFGFrame.lua:318).
-- On compare le relevé au précédent, par GUID. En combat un GUID ou un nom peut être secret :
-- un relevé incomplet est ignoré, le dernier relevé sûr reste la référence.
---------------------------------------------------------------------------
local groupe       -- dernier relevé sûr { membres = { [GUID] = prénom ou false }, nombre = }, ou nil (inconnu)
local niveaux = {} -- [GUID] = niveau

-- IsInRaid et UnitIsGroupLeader : employées par Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:597
-- et Shared/SlashCommands.lua:1276. Facultatives ici : absentes, on fait sans.
local function enRaid()
	local raid = S.Appeler("IsInRaid")
	if secret(raid) then return nil end
	return raid and true or false
end

local function jeSuisChef()
	local chef = S.Appeler("UnitIsGroupLeader", "player")
	if secret(chef) then return nil end
	return chef and true or false
end

-- Renvoie le relevé du groupe, et `false` en second s'il n'est pas sûr (une valeur illisible).
-- UnitName rend le prénom puis le nom (Fenetre.lua, S.NomComplet) : la cible d'une émote reste
-- le prénom seul, comme pour l'échange testé en jeu le 22/11/2026.
local function releverGroupe()
	local releve, sur = { membres = {}, nombre = 0 }, true
	local nouveauxNiveaux = {}
	for i = 1, 4 do
		local unite = "party" .. i
		local existe = UnitExists(unite)
		if secret(existe) then
			sur = false
		elseif existe then
			local guid = chaine(UnitGUID(unite))
			if guid then
				releve.membres[guid] = chaine((UnitName(unite))) or false
				releve.nombre = releve.nombre + 1
				local niveau = nombre(UnitLevel(unite))
				if niveau and niveau > 0 then nouveauxNiveaux[guid] = niveau end
			else
				sur = false
			end
		end
	end
	return releve, sur, nouveauxNiveaux
end

-- `silencieux` : on apprend le groupe sans rien proposer (activation, écran de chargement).
local function groupeChange(silencieux)
	local raid = enRaid()
	if raid ~= false then
		-- En raid « party1..4 » n'est que mon sous-groupe : on ne suit plus rien, et le premier
		-- relevé après le raid sera appris sans rien proposer.
		groupe = nil
		return
	end
	local releve, sur, nouveauxNiveaux = releverGroupe()
	if not sur then return end
	local avant = groupe
	groupe, niveaux = releve, nouveauxNiveaux
	if silencieux or not avant or GetTime() < silenceJusqua then return end
	local id, nom, detail = R.ComparerGroupe(avant, releve, jeSuisChef())
	if id then E.Proposer(id, nom or nil, detail) end
end

ns.Ecouter("GROUP_ROSTER_UPDATE", function()
	if not ns.Actif(ID) then return end
	groupeChange(false)
end)

ns.Ecouter("UNIT_LEVEL", function(unite)
	if not ns.Actif(ID) then return end
	unite = chaine(unite)
	if not unite or not unite:find("^party%d$") then return end
	local guid, niveau = chaine(UnitGUID(unite)), nombre(UnitLevel(unite))
	if not (guid and niveau and niveau > 0) then return end
	local avant = niveaux[guid]
	niveaux[guid] = niveau
	if not avant or niveau <= avant then return end
	local nom = chaine((UnitName(unite)))
	if nom then E.Proposer("niveauGroupe", nom, "niveau " .. niveau) end
end)

---------------------------------------------------------------------------
-- Lieu de repos : auberge ou ville. PLAYER_UPDATE_RESTING (UnitDocumentation.lua:3992) puis
-- IsResting (PlayerScriptDocumentation.lua:1471) ; on ne propose qu'en y entrant.
---------------------------------------------------------------------------
local auRepos -- true, false, ou nil tant qu'on ne sait pas

local function lireRepos()
	local repos = S.Appeler("IsResting")
	if secret(repos) then return nil end
	return repos and true or false
end

ns.Ecouter("PLAYER_UPDATE_RESTING", function()
	if not ns.Actif(ID) then return end
	local repos = lireRepos()
	if repos == nil then return end
	local avant = auRepos
	auRepos = repos
	if repos and avant == false and GetTime() >= silenceJusqua then E.Proposer("repos") end
end)

-- Après un écran de chargement (connexion, entrée dans un donjon), le jeu annonce d'un coup le
-- groupe et le repos : on les réapprend sans rien proposer pendant quelques secondes.
ns.Ecouter("PLAYER_ENTERING_WORLD", function()
	if not ns.Actif(ID) then return end
	silenceJusqua = GetTime() + SILENCE_ARRIVEE
	auRepos = lireRepos()
	groupeChange(true)
end)

---------------------------------------------------------------------------
-- Duel proposé : DUEL_REQUESTED donne le nom du joueur (DuelInfoDocumentation.lua:35-40).
-- DUEL_FINISHED n'est pas écouté : il part aussi quand le duel est refusé et ne dit pas qui a gagné.
---------------------------------------------------------------------------
ns.Ecouter("DUEL_REQUESTED", function(nom)
	if not ns.Actif(ID) then return end
	nom = chaine(nom)
	if nom then E.Proposer("duel", nom) end
end)

---------------------------------------------------------------------------
-- Haut fait : ACHIEVEMENT_EARNED (AchievementInfoDocumentation.lua:96-102) ; le nom est le
-- deuxième retour de GetAchievementInfo (Blizzard_Statistics/Camelot/StatisticsFrame.lua:123).
---------------------------------------------------------------------------
ns.Ecouter("ACHIEVEMENT_EARNED", function(id, dejaGagne)
	if not ns.Actif(ID) then return end
	id = nombre(id)
	if not id then return end
	-- `dejaGagne` peut être absent (Nilable) ; secret ou vrai, on ne propose rien.
	if secret(dejaGagne) or dejaGagne == true then return end
	local _, nom = S.Appeler("GetAchievementInfo", id)
	E.Proposer("hautFait", nil, chaine(nom))
end)

---------------------------------------------------------------------------
-- Butin rare, pour moi ou pour un compagnon : CHAT_MSG_LOOT (ChatInfoDocumentation.lua:1816-1838).
-- Le 12e argument est le GUID de celui qui reçoit (même usage dans la Chronique et dans
-- ForeverGoalTracker/Core.lua:15517). Les jets de dés passent aussi par cet événement : la ligne
-- doit en plus avoir la forme « vous recevez le butin » (LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE)
-- ou « Untel reçoit le butin » (LOOT_ITEM, LOOT_ITEM_MULTIPLE : Blizzard_ChatFrame/Mainline/
-- BattlegroundChatFilters.lua:11 ; ForeverDungeonJournal/Systems/RunLog.lua:169).
---------------------------------------------------------------------------
local motifsMoi, motifsAutres = {}, {}

local function lireMotifs(noms)
	local motifs = {}
	for _, nom in ipairs(noms) do
		local motif = R.MotifDeFormat(chaine(ns.Resoudre(nom)))
		if motif then motifs[#motifs + 1] = motif end
	end
	return motifs
end

ns.Ecouter("CHAT_MSG_LOOT", function(texte, _, _, _, _, _, _, _, _, _, _, guid)
	if not ns.Actif(ID) then return end
	local voulus = E.Reglages().declencheurs
	if voulus.butin ~= true and voulus.butinGroupe ~= true then return end
	texte, guid = chaine(texte), chaine(guid)
	if not (texte and guid) then return end
	local moi = chaine(UnitGUID("player"))
	local id, cible
	if moi and guid == moi then
		if not R.CorrespondA(texte, motifsMoi) then return end
		id = "butin"
	elseif groupe and groupe.membres[guid] ~= nil then
		if not R.CorrespondA(texte, motifsAutres) then return end
		id, cible = "butinGroupe", groupe.membres[guid] or nil
	else
		return
	end
	local butin = R.LireButin(texte)
	if not butin then return end
	local qualite = butin.qualite
	-- Lien d'une autre forme : on demande au jeu ; nil si l'objet n'est pas encore en cache.
	if qualite == nil then qualite = nombre((S.Appeler("C_Item.GetItemQualityByID", butin.id))) end
	if not qualite or qualite < R.QUALITE_RARE then return end
	E.Proposer(id, cible, butin.nom)
end)

---------------------------------------------------------------------------
-- Métiers : un palier de 75 points franchi, comme la Chronique (SKILL_LINES_CHANGED :
-- SkillInfoDocumentation.lua:105 ; C_SkillInfo.GetNumSkillLines et GetSkillLineInfo : :41 et :59).
-- Le premier relevé d'une compétence ne dit rien : il sert de point de départ.
---------------------------------------------------------------------------
-- Compétences qui ne sont pas des métiers : armes (Blizzard_UIPanels_Game/Camelot/SkillsFrame.lua:11-28)
-- et défense (:34). Les compétences de classe sont écartées par leur catégorie, 7 (:30-32).
local PAS_UN_METIER = {
	[43] = true, [44] = true, [45] = true, [46] = true, [54] = true, [55] = true, [136] = true, [160] = true,
	[172] = true, [173] = true, [176] = true, [226] = true, [228] = true, [229] = true, [162] = true, [3014] = true,
	[95] = true,
}
local CATEGORIE_DE_CLASSE = 7
local metiers = {} -- [nom] = rang, pour cette session

local function lireMetiers(silencieux)
	local combien = nombre((S.Appeler("C_SkillInfo.GetNumSkillLines")))
	if not combien then return end
	for i = 1, combien do
		local info = S.Appeler("C_SkillInfo.GetSkillLineInfo", i)
		if not secret(info) and type(info) == "table" then
			local entete = info.isHeader
			if not secret(entete) and not entete then
				local nom, rang = chaine(info.name), nombre(info.rank)
				local idMetier, categorie = nombre(info.skillID), nombre(info.skillLineCategoryID)
				if nom and rang and not (idMetier and PAS_UN_METIER[idMetier]) and categorie ~= CATEGORIE_DE_CLASSE then
					local palier = R.PalierFranchi(metiers[nom], rang)
					metiers[nom] = rang
					if palier and not silencieux then E.Proposer("metier", nil, nom .. " : " .. palier) end
				end
			end
		end
	end
end

ns.Ecouter("SKILL_LINES_CHANGED", function()
	if not ns.Actif(ID) then return end
	lireMetiers(false)
end)

---------------------------------------------------------------------------
-- Quête rendue alors qu'on est en groupe : QUEST_TURNED_IN (QuestLogDocumentation.lua:1396) ;
-- le titre par C_QuestLog.GetTitleForQuestID (:668). Désactivé par défaut : cela revient souvent.
---------------------------------------------------------------------------
ns.Ecouter("QUEST_TURNED_IN", function(idQuete)
	if not ns.Actif(ID) then return end
	if E.Reglages().declencheurs.quete ~= true then return end
	if not groupe or groupe.nombre == 0 then return end
	idQuete = nombre(idQuete)
	local titre = idQuete and chaine((S.Appeler("C_QuestLog.GetTitleForQuestID", idQuete))) or nil
	E.Proposer("quete", nil, titre)
end)

---------------------------------------------------------------------------
-- EXPÉRIMENTAL, désactivé par défaut : un autre joueur me donne un buff.
-- UNIT_AURA est secret quand les auras sont restreintes : hors combat seulement, et chaque
-- valeur est testée avant usage. Au moindre doute, on ne propose rien.
---------------------------------------------------------------------------
local function donneur(aura)
	if secret(aura) or type(aura) ~= "table" then return nil end
	local aide, source = aura.isHelpful, aura.sourceUnit
	if secret(aide) or aide ~= true then return nil end
	source = chaine(source)
	if not source then return nil end
	local estJoueur = UnitIsPlayer(source)
	if secret(estJoueur) or not estJoueur then return nil end
	local estMoi = UnitIsUnit(source, "player")
	if secret(estMoi) or estMoi then return nil end
	return chaine((UnitName(source)))
end

local function aurasChangees(unite, info)
	if not ns.Actif(ID) or InCombatLockdown() then return end
	if E.Reglages().declencheurs.buff ~= true then return end
	if secret(unite) or unite ~= "player" then return end
	if secret(info) or type(info) ~= "table" then return end
	local complet, ajoutees = info.isFullUpdate, info.addedAuras
	if secret(complet) or complet or secret(ajoutees) or type(ajoutees) ~= "table" then return end
	for _, aura in ipairs(ajoutees) do
		local nom = donneur(aura)
		if nom then
			E.Proposer("buff", nom, chaine(aura.name))
			return
		end
	end
end

-- UNIT_AURA arrive très souvent : on ne s'y abonne que si le déclencheur a été activé un jour.
local aurasEcoutees = false
local function ecouterAuras()
	if aurasEcoutees then return end
	aurasEcoutees = true
	ns.Ecouter("UNIT_AURA", aurasChangees)
end

---------------------------------------------------------------------------
-- Réglages : enregistrés, appliqués tout de suite
---------------------------------------------------------------------------
function E.ReglerDeclencheur(id, actif)
	if not R.Trouver(id) then return end
	E.Reglages().declencheurs[id] = actif and true or false
	if id == "buff" and actif then ecouterAuras() end
end

function E.ReglerDuree(secondes)
	E.Reglages().duree = R.Duree(secondes)
	return E.Reglages().duree
end

function E.ReglerPause(secondes)
	E.Reglages().pause = R.Pause(secondes)
	return E.Reglages().pause
end

function E.ReglerTon(ton)
	E.Reglages().ton = R.Ton(ton)
	return E.Reglages().ton
end

---------------------------------------------------------------------------
-- Module et commande
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Émotes proposées",
	description = "Quand il se passe quelque chose (niveau, résurrection, boss vaincu, échange, émote reçue, arrivée dans un groupe, beau butin…), une petite fenêtre illustrée propose jusqu'à quatre émotes pendant quelques secondes. Un clic sur une émote l'envoie ; la croix ou un clic droit ferme. Rien n'est jamais envoyé sans clic.",
	activer = function()
		if not (C_ChatInfo and C_ChatInfo.PerformEmote) then return false, "fonction d'émote absente" end
		if E.Reglages().declencheurs.buff == true then ecouterAuras() end
		motifsMoi = lireMotifs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE" })
		motifsAutres = lireMotifs({ "LOOT_ITEM", "LOOT_ITEM_MULTIPLE" })
		-- À la connexion le jeu annonce le groupe et le repos juste après : rien à proposer pour cela.
		silenceJusqua = GetTime() + SILENCE_ARRIVEE
		groupe, auRepos = nil, lireRepos()
		groupeChange(true)
		lireMetiers(true)
		return true
	end,
	desactiver = function()
		E.Fermer()
		resurrecteur, partenaire, groupe, auRepos = nil, nil, nil, nil
	end,
})

ns.Commande("emote", function(suite) E.Essayer(suite) end, "/zant emote : affiche une proposition d'émotes d'essai (/zant emote thank pour mettre une émote en premier)")
