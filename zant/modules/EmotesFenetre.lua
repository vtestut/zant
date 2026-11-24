-- zant, fenêtre d'émotes (0.6.2, décisions D34 à D37) : une petite fenêtre à part, ouverte et
-- fermée par un raccourci du jeu (catégorie zant, Bindings.xml) ou par /zant emotes. Dedans : les
-- émotes du catalogue (EmotesRegles.lua, R.EMOTES) que ce client connaît, huit par page (deux
-- colonnes, quatre lignes) avec des flèches pour changer de page, une barre de recherche (libellé
-- et commande, sans accents ni majuscules) et deux rangées d'onglets : Toutes / Action /
-- Classiques / Drôles, puis Préférées / Mes émotes. Les dernières émotes utilisées viennent en tête.
-- « Mes émotes » (D37) : des émotes personnalisées (un nom, jusqu'à cinq émotes du jeu lancées
-- l'une après l'autre, une phrase libre facultative), créées et modifiées dans un petit éditeur
-- collé à la fenêtre ; pendant l'édition, un clic sur une émote du jeu l'ajoute au lieu de l'envoyer.
-- Règle absolue, comme les émotes proposées : rien ne part sans un clic gauche ou la touche Entrée.
-- Les envois passent par ns.Emotes.Envoyer et ns.Emotes.EnvoyerPhrase, seuls envois de tout zant.
-- Seule exception voulue par Virgile : les émotes suivantes d'une émote personnalisée partent
-- quelques secondes après le clic qui l'a lancée.
-- Tout est ordinaire (non sécurisé) et parenté à UIParent : la fenêtre s'ouvre aussi en combat.
-- Même finition que la petite fenêtre de proposition : cadre, boutons et tons viennent de
-- Emotes.lua ; le filtre des émotes que ce client connaît aussi (E.Disponible), sans copie.
-- Logique pure (recherche, tri, récentes, créations) : EmotesRegles.lua.
local _, ns = ...

local R = ns.EmotesRegles
local E = ns.Emotes
local S = ns.Style
local F = {}
ns.EmotesFenetre = F

local ID = "emotesFenetre"
local NOM_CADRE = "ZantEmotes"   -- nom global : exigé par UISpecialFrames (fermeture par Échap)
local ACTION = "ZANT_EMOTES"     -- le raccourci (Bindings.xml)
local FONDU = 0.15               -- secondes d'apparition
-- La grille : deux colonnes, quatre lignes, huit émotes par page (demande de Virgile, D35).
local COLONNES, LIGNES = 2, 4
local PAR_PAGE = COLONNES * LIGNES
-- 138 de large (310 pour la fenêtre) : de quoi faire tenir les onglets du sélecteur (D36).
local LARGEUR_BOUTON, HAUTEUR_BOUTON, ECART_X, ECART_Y = 138, 24, 6, 5
local MARGE = 14
local LARGEUR = 2 * MARGE + COLONNES * LARGEUR_BOUTON + (COLONNES - 1) * ECART_X -- 310
local LARGEUR_UTILE = LARGEUR - 2 * MARGE
local Y = { titre = -12, trait = -36, recherche = -44, filtres = -70, filtres2 = -93, grille = -120 }
Y.pages = Y.grille - LIGNES * (HAUTEUR_BOUTON + ECART_Y) - 3
-- Sous les flèches de page, une marge seulement : la ligne « Fermer après l'envoi » est retirée (D38).
local HAUTEUR = -Y.pages + 20 + 14
-- L'éditeur garde sa hauteur (ses champs l'occupent toute) : il dépasse un peu sous la fenêtre.
local LARGEUR_EDITEUR, HAUTEUR_EDITEUR = 232, 301
-- Couleur du libellé : classique en or (celle des boutons de proposition), drôle en orange
-- (S.ORANGE), émote personnalisée en bleu clair, « + Nouvelle émote » en blanc.
local COULEURS = {
	classique = { 1, 0.82, 0 }, drole = S.ORANGE, creation = { 0.55, 0.85, 1 }, nouvelle = { 1, 1, 1 },
}
-- L'étoile des préférées : un atlas du jeu, pris seulement s'il existe sur ce client
-- (Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseSearchBar.lua:40 ;
-- Blizzard_Collections/Classic/Blizzard_PetCollection.xml:85). Sinon une astérisque devant le libellé.
local ETOILES = { "auctionhouse-icon-favorite", "PetJournal-FavoritesIcon" }

local reglages, perso
local fenetre, editeur
local filtre = "toutes"
local recherche = ""
local affichees = {} -- toute la liste filtrée, dans l'ordre
local page = 1
local fonduDepuis
local atlasEtoile    -- nil : pas encore cherché ; false : aucun sur ce client
-- L'émote personnalisée en cours d'écriture, ou nil :
-- { index = (rang dans les créations, ou nil si nouvelle), etapes = { jetons }, ecart = , confirmer = }
local edition
local lancement = 0  -- change à chaque lancement : les émotes encore en attente du précédent sont abandonnées

-- Une valeur secrète ne se compare pas et ne se concatène pas : on la teste avant tout usage.
local function secret(valeur)
	return issecretvalue ~= nil and issecretvalue(valeur)
end

local function chaine(valeur)
	if secret(valeur) or type(valeur) ~= "string" or valeur == "" then return nil end
	return valeur
end

-- Le texte d'une de nos zones de saisie ; "" s'il est illisible.
local function texteDe(saisie)
	local texte = saisie:GetText()
	if secret(texte) or type(texte) ~= "string" then return "" end
	return texte
end

-- Réglages du compte : position de la fenêtre, émotes personnalisées (communes à tous les
-- personnages, D37). Le réglage « Fermer après l'envoi », retiré en 0.6.6 (D38), est oublié :
-- la fenêtre reste toujours ouverte après un envoi.
function F.Reglages()
	if not reglages or ZantDB[ID] ~= reglages then
		reglages = ns.Reglages(ID, { position = {}, creations = {} })
		reglages.fermerApresEnvoi = nil
	end
	return reglages
end

-- Une fois par personnage (D36) : les émotes de l'onglet « Action » sortent des préférées, à la
-- demande de Virgile (il les y avait mises pour les regrouper). Il peut les y remettre ensuite.
local function sortirLesActions(memo)
	if memo.actionsSorties == true then return end
	for jeton in pairs(R.ACTIONS) do memo.preferees[jeton] = nil end
	memo.actionsSorties = true
end

-- Par personnage : préférées ({ [jeton] = true }) et dernières utilisées (liste de jetons).
function F.Perso()
	if not perso or ZantCharDB[ID] ~= perso then
		perso = ns.ReglagesPerso(ID, { preferees = {}, recentes = {} })
		sortirLesActions(perso)
	end
	return perso
end

---------------------------------------------------------------------------
-- La cible
---------------------------------------------------------------------------
-- Renvoie le nom à passer à l'envoi et le texte à afficher.
-- Un autre joueur dont le nom se lit : son nom, comme la fenêtre de proposition (qui passe un nom).
-- Sinon (créature, nom secret en combat) : nil, et le jeu vise lui-même la cible courante, comme
-- son propre menu d'émotes (Blizzard_ChatFrameBase/Mainline/ChatFrameMenuButton.lua:98).
-- UnitExists, UnitName, UnitIsPlayer, UnitIsUnit : déjà au registre (Dependances.lua, « emotes »).
local function lireCible()
	local existe = UnitExists("target")
	if secret(existe) then return nil, "ta cible" end
	if not existe then return nil, nil end
	local nom = chaine((UnitName("target")))
	local moi = UnitIsUnit("target", "player")
	if secret(moi) then return nil, nom or "ta cible" end
	if moi then return nil, "toi-même" end
	local joueur = UnitIsPlayer("target")
	if not secret(joueur) and joueur and nom then return nom, nom end
	return nil, nom or "ta cible"
end
F.LireCible = lireCible -- pour les essais

local function majCible()
	if not fenetre then return end
	local _, texte = lireCible()
	fenetre.cible:SetText(texte and ("Vers : |cffffffff" .. texte:gsub("|", "||") .. "|r") or "|cff909090Sans cible|r")
end

---------------------------------------------------------------------------
-- Pages
---------------------------------------------------------------------------
local function nombrePages()
	return math.max(1, math.ceil(#affichees / PAR_PAGE))
end

-- Les éléments de la page affichée.
local function visibles()
	local liste = {}
	for i = 1, PAR_PAGE do
		local element = affichees[(page - 1) * PAR_PAGE + i]
		if not element then break end
		liste[i] = element
	end
	return liste
end

---------------------------------------------------------------------------
-- Envois
---------------------------------------------------------------------------
-- Envoie une émote du jeu. Appelé seulement par un clic gauche ou par Entrée.
-- L'émote est notée en tête des récentes ; l'ordre affiché ne change qu'au prochain tri
-- (ouverture, filtre, recherche) : les boutons ne bougent pas sous la souris.
local function envoyer(element)
	if not element then return false end
	local nom = lireCible()
	E.Envoyer(element.jeton, nom)
	R.NoterRecente(F.Perso().recentes, element.jeton)
	return true
end

-- Lance une émote personnalisée (clic gauche ou Entrée) : la phrase et la première émote tout
-- de suite, les suivantes chacune `ecart` secondes après la précédente (C_Timer.After, déjà au
-- registre). Écart 0 : tout part au même clic. La cible est lue une fois, au clic. Une émote
-- devenue inconnue du client est sautée. Un nouveau lancement abandonne ce qui restait du précédent.
-- Non prouvé : que le jeu accepte une émote envoyée hors du clic (PerformEmote « HasRestrictions »,
-- ChatInfoDocumentation.lua:453) ; si non, l'écart 0 reste possible.
local function lancer(creation)
	lancement = lancement + 1
	local mien = lancement
	local nom = lireCible()
	if creation.phrase then E.EnvoyerPhrase(creation.phrase) end
	local ecart, rang = R.Ecart(creation.ecart), 0
	for _, jeton in ipairs(creation.etapes or {}) do
		if R.EMOTES[jeton] and E.Disponible(jeton) then
			local delai = rang * ecart
			rang = rang + 1
			if delai == 0 then
				E.Envoyer(jeton, nom)
			else
				C_Timer.After(delai, function()
					if lancement == mien then E.Envoyer(jeton, nom) end
				end)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Préférées
---------------------------------------------------------------------------
local function poserEtoile(bouton, element)
	if element and element.preferee then
		if atlasEtoile then
			bouton.etoile:Show()
			bouton.libelle:SetText(element.libelle)
		else
			bouton.etoile:Hide()
			bouton.libelle:SetText("* " .. element.libelle)
		end
	else
		bouton.etoile:Hide()
		if element then bouton.libelle:SetText(element.libelle) end
	end
end

-- Clic droit : ajoute ou retire des préférées (par personnage). Sous « Préférées », la liste est
-- refaite (en restant sur la page, si elle existe encore) ; ailleurs seule l'étoile change.
local function basculerPreferee(bouton)
	local element = bouton.element
	if not element then return end
	local preferees = F.Perso().preferees
	if preferees[element.jeton] then
		preferees[element.jeton] = nil
		element.preferee = false
	else
		preferees[element.jeton] = true
		element.preferee = true
	end
	S.Son(element.preferee and "oui" or "non")
	if filtre == "preferees" then
		F.Rafraichir(true)
	else
		poserEtoile(bouton, element)
	end
end

---------------------------------------------------------------------------
-- La liste
---------------------------------------------------------------------------
local function messageVide()
	if filtre == "mes" then return "Aucune de tes émotes ne correspond à cette recherche." end
	if recherche ~= "" then return "Aucune émote ne correspond à cette recherche." end
	if filtre == "preferees" then return "Pas encore de préférée : clic droit sur une émote pour l'ajouter." end
	return "Aucune émote à montrer."
end

local function teinterFleche(fleche, utilisable)
	fleche:SetEnabled(utilisable)
	fleche:SetAlpha(utilisable and 1 or 0.35)
end

-- Montre la page courante.
local function dessiner()
	local liste = visibles()
	for i, bouton in ipairs(fenetre.boutons) do
		local element = liste[i]
		bouton.element = element
		if element then
			local couleur = COULEURS[element.sorte or (element.drole and "drole" or "classique")]
			bouton.libelle:SetTextColor(couleur[1], couleur[2], couleur[3])
			poserEtoile(bouton, element)
			bouton:Show()
		else
			bouton:Hide()
		end
	end
	if #affichees == 0 then
		fenetre.vide:SetText(messageVide())
		fenetre.vide:Show()
	else
		fenetre.vide:Hide()
	end
	local total = nombrePages()
	fenetre.numero:SetText(page .. " / " .. total)
	teinterFleche(fenetre.precedente, page > 1)
	teinterFleche(fenetre.suivante, page < total)
	E.CacherInfobulle()
end

-- Refait la liste. `garderPage` : rester sur la page courante (bornée) ; sinon retour page 1.
function F.Rafraichir(garderPage)
	if not fenetre then return end
	if filtre == "mes" then
		affichees = R.ListeCreations(F.Reglages().creations, recherche)
	else
		local p = F.Perso()
		affichees = R.ListeFenetre({
			filtre = filtre, recherche = recherche, preferees = p.preferees, recentes = p.recentes,
			disponible = E.Disponible, commandeDe = E.CommandeDuJeu,
		})
	end
	if not garderPage then page = 1 end
	page = math.max(1, math.min(page, nombrePages()))
	dessiner()
	majCible()
end

-- Avance ou recule d'une page (flèches). Sans effet au bord.
function F.ChangerPage(pas)
	if not fenetre then return end
	local nouvelle = math.max(1, math.min(page + pas, nombrePages()))
	if nouvelle == page then return end
	page = nouvelle
	S.Son("page")
	dessiner()
end

-- Change d'onglet : les deux rangées suivent (celle qui n'a pas cet onglet n'en éclaire aucun).
function F.ChoisirFiltre(valeur)
	filtre = valeur
	if fenetre then
		fenetre.filtres:Regler(valeur)
		fenetre.filtres2:Regler(valeur)
		F.Rafraichir()
	end
end

---------------------------------------------------------------------------
-- L'éditeur des émotes personnalisées
---------------------------------------------------------------------------
local function direEditeur(texte, erreur)
	editeur.message:SetText(texte or "")
	if erreur then
		editeur.message:SetTextColor(S.ROUGE[1], S.ROUGE[2], S.ROUGE[3])
	else
		editeur.message:SetTextColor(S.GRIS[1], S.GRIS[2], S.GRIS[3])
	end
end

local function dessinerEditeur()
	for i, ligne in ipairs(editeur.lignes) do
		local jeton = edition.etapes[i]
		if jeton then
			ligne.texte:SetText(i .. ". " .. (R.EMOTES[jeton] and R.EMOTES[jeton][1] or jeton))
			ligne.retirer:Show()
		else
			ligne.texte:SetText("|cff606060" .. i .. ". —|r")
			ligne.retirer:Hide()
		end
	end
	editeur.ecart:Regler(edition.ecart)
	if edition.index then
		editeur.supprimer:Show()
		editeur.supprimer.libelle:SetText(edition.confirmer and "Vraiment ?" or "Supprimer")
	else
		editeur.supprimer:Hide()
	end
end

local function fermerEditeur()
	edition = nil
	if editeur then
		editeur.nom:ClearFocus()
		editeur.phrase:ClearFocus()
		editeur:Hide()
	end
end
F.FermerEditeur = fermerEditeur

local function ajouterEtape(jeton)
	if #edition.etapes >= R.MAX_ETAPES then
		direEditeur(R.MAX_ETAPES .. " émotes au plus.", true)
		return
	end
	edition.etapes[#edition.etapes + 1] = jeton
	edition.confirmer = nil
	S.Son("oui")
	direEditeur("")
	dessinerEditeur()
end

local function enregistrer()
	local creation, raison = R.ValiderCreation(texteDe(editeur.nom), edition.etapes, texteDe(editeur.phrase), edition.ecart)
	if not creation then
		direEditeur(raison, true)
		return
	end
	local creations = F.Reglages().creations
	if edition.index and creations[edition.index] then
		creations[edition.index] = creation
	else
		creations[#creations + 1] = creation
	end
	S.Son("oui")
	fermerEditeur()
	F.ChoisirFiltre("mes")
end

-- Premier clic : demande confirmation ; second clic : supprime pour de bon.
local function supprimer()
	if not edition or not edition.index then return end
	if not edition.confirmer then
		edition.confirmer = true
		direEditeur("Clique encore pour la supprimer pour de bon.", true)
		dessinerEditeur()
		return
	end
	table.remove(F.Reglages().creations, edition.index)
	S.Son("non")
	fermerEditeur()
	F.ChoisirFiltre("mes")
end

-- Une étiquette et une zone de saisie (même modèle que la recherche).
local function creerChamp(parent, y, titre, lettres, invite)
	local etiquette = parent:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	etiquette:SetPoint("TOPLEFT", parent, "TOPLEFT", MARGE + 2, y)
	etiquette:SetText(titre)
	local saisie = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
	saisie:SetSize(LARGEUR_EDITEUR - 2 * MARGE - 10, 20)
	saisie:SetPoint("TOPLEFT", parent, "TOPLEFT", MARGE + 6, y - 14)
	saisie:SetAutoFocus(false)
	saisie:SetMaxLetters(lettres)
	saisie:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	if invite then
		saisie.invite = saisie:CreateFontString(nil, "OVERLAY", "GameFontDisable")
		saisie.invite:SetPoint("LEFT", saisie, "LEFT", 2, 0)
		saisie.invite:SetText(invite)
		saisie:SetScript("OnTextChanged", function(self)
			if texteDe(self) == "" then self.invite:Show() else self.invite:Hide() end
		end)
	end
	return saisie
end

local function creerEditeur()
	editeur = E.CreerCadreBorde("Frame", fenetre, E.TONS.fenetre, E.DECOR.FOND, 0.96)
	editeur:SetSize(LARGEUR_EDITEUR, HAUTEUR_EDITEUR)
	editeur:EnableMouse(true)
	editeur:Hide()

	local or_ = S.OR
	editeur.titre = editeur:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	editeur.titre:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE + 2, -14)
	local fermer = E.CreerBouton(editeur, 22, 20, "GameFontNormalSmall", E.TONS.fermer, fermerEditeur)
	fermer:SetPoint("TOPRIGHT", editeur, "TOPRIGHT", -9, -9)
	fermer.libelle:SetText("X")
	fermer.infobulle = function() return "Annuler", "Ferme l'éditeur sans rien enregistrer." end
	local trait = editeur:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE, -36)
	trait:SetPoint("RIGHT", editeur, "RIGHT", -MARGE, 0)
	trait:SetColorTexture(or_[1], or_[2], or_[3], 0.35)

	editeur.nom = creerChamp(editeur, -42, "Nom", R.MAX_NOM, "ex. Grande entrée")

	local aide = editeur:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	aide:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE + 2, -82)
	aide:SetText("Émotes : clique-les dans la fenêtre.")
	editeur.lignes = {}
	for i = 1, R.MAX_ETAPES do
		local y = -98 - (i - 1) * 18
		local ligne = {}
		ligne.texte = editeur:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		ligne.texte:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE + 6, y - 2)
		ligne.retirer = E.CreerBouton(editeur, 18, 16, "GameFontNormalSmall", E.TONS.fermer, function()
			table.remove(edition.etapes, i)
			edition.confirmer = nil
			direEditeur("")
			dessinerEditeur()
		end)
		ligne.retirer:SetPoint("TOPRIGHT", editeur, "TOPRIGHT", -MARGE, y)
		ligne.retirer.libelle:SetText("x")
		ligne.retirer.infobulle = function() return "Retirer cette émote" end
		editeur.lignes[i] = ligne
	end

	editeur.phrase = creerChamp(editeur, -192, "Phrase dite (facultatif)", R.MAX_PHRASE, "ex. lève son verre")

	local etiquetteEcart = editeur:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	etiquetteEcart:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE + 2, -236)
	etiquetteEcart:SetText("Écart")
	editeur.ecart = S.Selecteur(editeur, {
		choix = R.ECARTS, largeur = 156, hauteur = 19,
		surChoix = function(valeur)
			edition.ecart = valeur
			dessinerEditeur()
		end,
	})
	editeur.ecart:SetPoint("TOPRIGHT", editeur, "TOPRIGHT", -MARGE, -232)

	editeur.message = editeur:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	editeur.message:SetPoint("TOPLEFT", editeur, "TOPLEFT", MARGE + 2, -255)
	editeur.message:SetPoint("RIGHT", editeur, "RIGHT", -MARGE, 0)
	editeur.message:SetJustifyH("LEFT")
	editeur.message:SetWordWrap(false)

	editeur.enregistrer = E.CreerBouton(editeur, 100, 22, "GameFontNormalSmall", E.TONS.emote, enregistrer)
	editeur.enregistrer:SetPoint("BOTTOMLEFT", editeur, "BOTTOMLEFT", MARGE, 12)
	editeur.enregistrer.libelle:SetText("Enregistrer")
	editeur.supprimer = E.CreerBouton(editeur, 90, 22, "GameFontNormalSmall", E.TONS.fermer, supprimer)
	editeur.supprimer:SetPoint("BOTTOMRIGHT", editeur, "BOTTOMRIGHT", -MARGE, 12)
end

-- Ouvre l'éditeur, vide (`index` nil) ou sur une création existante. L'éditeur se colle à droite
-- de la fenêtre, ou à gauche s'il sortirait de l'écran (GetRight : position en pixels d'interface).
local function ouvrirEditeur(index)
	local creations = F.Reglages().creations
	local source = index and creations[index] or nil
	if not source and #creations >= R.MAX_CREATIONS then
		ns.Dire("émotes personnalisées : " .. R.MAX_CREATIONS .. " au plus, supprimes-en une d'abord (clic droit dessus).")
		return
	end
	if not editeur then creerEditeur() end
	edition = { index = source and index or nil, etapes = {}, ecart = source and R.Ecart(source.ecart) or R.ECART_DEFAUT }
	for i, jeton in ipairs(source and source.etapes or {}) do edition.etapes[i] = jeton end
	editeur.titre:SetText(source and "Modifier l'émote" or "Nouvelle émote")
	editeur.nom:SetText(source and source.nom or "")
	editeur.phrase:SetText(source and source.phrase or "")
	direEditeur(source and "" or "Puis « Enregistrer ».")
	dessinerEditeur()
	editeur:ClearAllPoints()
	local droite, ecran = fenetre:GetRight(), UIParent:GetRight()
	if type(droite) == "number" and type(ecran) == "number" and droite + LARGEUR_EDITEUR + 4 > ecran then
		editeur:SetPoint("TOPRIGHT", fenetre, "TOPLEFT", -4, 0)
	else
		editeur:SetPoint("TOPLEFT", fenetre, "TOPRIGHT", 4, 0)
	end
	editeur:Show()
	-- Pour choisir des émotes, la grille quitte « Mes émotes ».
	if filtre == "mes" then F.ChoisirFiltre("toutes") end
	editeur.nom:SetFocus()
end
F.OuvrirEditeur = ouvrirEditeur

---------------------------------------------------------------------------
-- Clics sur la grille
---------------------------------------------------------------------------
-- Clic gauche (ou Entrée) sur un élément : selon sa sorte et selon que l'éditeur est ouvert.
local function utiliser(element)
	if not element then return end
	if element.sorte == "nouvelle" then
		ouvrirEditeur(nil)
	elseif element.sorte == "creation" then
		if edition then
			direEditeur("Ici, seules les émotes du jeu s'ajoutent.", true)
		else
			lancer(element.creation)
		end
	elseif edition then
		ajouterEtape(element.jeton)
	else
		envoyer(element)
	end
end

local function cliquerDroit(bouton)
	local element = bouton.element
	if not element or element.sorte == "nouvelle" then return end
	if element.sorte == "creation" then
		ouvrirEditeur(element.index)
	else
		basculerPreferee(bouton)
	end
end

-- Entrée : le premier élément de la page, en sautant « + Nouvelle émote ».
local function premierUtile()
	for _, element in ipairs(visibles()) do
		if element.sorte ~= "nouvelle" then return element end
	end
	return nil
end

local function infobulleDe(element)
	if element.sorte == "nouvelle" then
		return "Nouvelle émote", "Un nom, jusqu'à " .. R.MAX_ETAPES .. " émotes du jeu lancées l'une après l'autre, et une phrase si tu veux."
	end
	if element.sorte == "creation" then
		local creation = element.creation
		local lignes = {}
		if #creation.etapes > 0 then lignes[#lignes + 1] = R.ResumeCreation(creation) end
		if creation.phrase then lignes[#lignes + 1] = "« " .. creation.phrase:gsub("|", "||") .. " »" end
		if #creation.etapes > 1 then lignes[#lignes + 1] = "Écart : " .. R.Ecart(creation.ecart) .. " s" end
		lignes[#lignes + 1] = "Clic gauche : lancer. Clic droit : modifier ou supprimer."
		return element.libelle, table.concat(lignes, "\n")
	end
	local nom = lireCible()
	local action = edition and "Clic gauche : ajouter à l'émote en cours." or "Clic gauche : envoyer."
	local detail = R.Commande(element.jeton, nom, E.CommandeDuJeu(element.jeton))
		.. (element.drole and "  (drôle)" or "  (classique)")
		.. "\n" .. action .. " Clic droit : " .. (element.preferee and "retirer des préférées." or "ajouter aux préférées.")
	return element.libelle, detail
end

---------------------------------------------------------------------------
-- La fenêtre
---------------------------------------------------------------------------
local function animer(self)
	if not fonduDepuis then return end
	local part = (GetTime() - fonduDepuis) / FONDU
	if part >= 1 then
		fonduDepuis = nil
		self:SetAlpha(1)
	else
		self:SetAlpha(math.max(part, 0))
	end
end

-- Le raccourci de la fenêtre, pressé pendant que la recherche a le clavier : le jeu ne le lance
-- pas (la zone de saisie garde les touches), on ferme donc nous-mêmes. Script OnKeyDown sur une
-- zone de saisie : Blizzard_AutoComplete/AutoComplete.xml:12. L'accord (« ALT-E ») est lu par
-- ns.OptionsAddons.Accord (même recette que Blizzard_SharedXML/BindingUtil.lua:116-140), l'action
-- par GetBindingAction (Blizzard_Settings_Shared/Blizzard_Keybindings.lua:127).
local function toucheDansLaRecherche(_, touche)
	if touche == "ESCAPE" or touche == "ENTER" then return end
	local O = ns.OptionsAddons
	if not (O and O.Accord) then return end
	local accord = O.Accord(touche)
	if not accord then return end
	if chaine((S.Appeler("GetBindingAction", accord))) == ACTION then F.Fermer() end
end

local function creerFenetre()
	fenetre = E.CreerCadreBorde("Frame", UIParent, E.TONS.fenetre, E.DECOR.FOND, 0.96, NOM_CADRE)
	fenetre:SetSize(LARGEUR, HAUTEUR)
	fenetre:SetFrameStrata("HIGH")
	fenetre:SetClampedToScreen(true)
	fenetre:Hide()
	table.insert(UISpecialFrames, NOM_CADRE)

	local position = F.Reglages().position
	if position.point then
		fenetre:SetPoint(position.point, UIParent, position.pointRelatif, position.x, position.y)
	else
		fenetre:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
	end

	-- En-tête : titre, croix, cible, trait doré.
	local or_ = S.OR
	fenetre.titre = fenetre:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
	fenetre.titre:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE + 2, Y.titre - 1)
	fenetre.titre:SetText("Émotes")
	fenetre.non = E.CreerBouton(fenetre, 22, 20, "GameFontNormalSmall", E.TONS.fermer, function() F.Fermer() end)
	fenetre.non:SetPoint("TOPRIGHT", fenetre, "TOPRIGHT", -9, -9)
	fenetre.non.libelle:SetText("X")
	fenetre.non.infobulle = function() return "Fermer", "Échap ou le raccourci de la fenêtre font la même chose." end
	fenetre.cible = fenetre:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fenetre.cible:SetPoint("LEFT", fenetre.titre, "RIGHT", 8, 0)
	fenetre.cible:SetPoint("RIGHT", fenetre.non, "LEFT", -6, 0)
	fenetre.cible:SetJustifyH("RIGHT")
	fenetre.cible:SetWordWrap(false)
	local trait = fenetre:CreateTexture(nil, "ARTWORK")
	trait:SetHeight(1)
	trait:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE, Y.trait)
	trait:SetPoint("RIGHT", fenetre, "RIGHT", -MARGE, 0)
	trait:SetColorTexture(or_[1], or_[2], or_[3], 0.35)

	-- La recherche : une zone de saisie ordinaire sur le modèle du jeu « InputBoxTemplate »
	-- (Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml:70 ; déjà au registre). Méthodes :
	-- SetAutoFocus, SetMaxLetters, GetText, SetText, ClearFocus, SetFocus
	-- (SimpleEditBoxAPIDocumentation.lua:616, 769, 335, 891, 20, 668). Scripts : OnEscapePressed
	-- (InputBoxTemplates.xml:7), OnTextChanged (:199), OnEnterPressed (Shared/Frame/EventEditBox.xml:16).
	-- Son infobulle rappelle Entrée et Échap (la fenêtre est trop petite pour une ligne d'aide).
	local saisie = CreateFrame("EditBox", nil, fenetre, "InputBoxTemplate")
	saisie:SetSize(LARGEUR_UTILE - 10, 20)
	saisie:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE + 6, Y.recherche)
	saisie:SetAutoFocus(false)
	saisie:SetMaxLetters(30)
	saisie.invite = saisie:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	saisie.invite:SetPoint("LEFT", saisie, "LEFT", 2, 0)
	saisie.invite:SetText("Chercher une émote")
	saisie:SetScript("OnTextChanged", function(self)
		local texte = texteDe(self)
		if texte == "" then self.invite:Show() else self.invite:Hide() end
		if texte == recherche then return end
		recherche = texte
		F.Rafraichir()
	end)
	-- Entrée : le premier élément de la page sert. Échap : vide la recherche, puis ferme.
	saisie:SetScript("OnEnterPressed", function() utiliser(premierUtile()) end)
	saisie:SetScript("OnEscapePressed", function(self)
		if recherche ~= "" then
			self:SetText("")
			recherche = ""
			self.invite:Show()
			F.Rafraichir()
		else
			F.Fermer()
		end
	end)
	saisie:SetScript("OnKeyDown", toucheDansLaRecherche)
	saisie:SetScript("OnEnter", function(self)
		E.MontrerInfobulle(self, "Chercher une émote", "Par son nom ou sa commande. Entrée : envoie la première émote affichée. Échap : vide la recherche, puis ferme.")
	end)
	saisie:SetScript("OnLeave", E.CacherInfobulle)
	fenetre.saisie = saisie

	-- Les onglets : deux sélecteurs communs de la fenêtre zant (Fenetre.lua, S.Selecteur), un par
	-- rangée. 19 de haut : la petite police du sélecteur (policeDe), pour que les noms tiennent.
	local function choisir(valeur) F.ChoisirFiltre(valeur) end
	fenetre.filtres = S.Selecteur(fenetre, { choix = R.FiltresDeLaRangee(1), largeur = LARGEUR_UTILE, hauteur = 19, surChoix = choisir })
	fenetre.filtres:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE, Y.filtres)
	fenetre.filtres2 = S.Selecteur(fenetre, { choix = R.FiltresDeLaRangee(2), largeur = LARGEUR_UTILE, hauteur = 19, surChoix = choisir })
	fenetre.filtres2:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE, Y.filtres2)
	fenetre.filtres:Regler(filtre)
	fenetre.filtres2:Regler(filtre)

	-- La grille : huit boutons, réutilisés à chaque page.
	atlasEtoile = false
	for _, nom in ipairs(ETOILES) do
		if S.AtlasInfo(nom) then
			atlasEtoile = nom
			break
		end
	end
	fenetre.boutons = {}
	for i = 1, PAR_PAGE do
		local bouton = E.CreerBouton(fenetre, LARGEUR_BOUTON, HAUTEUR_BOUTON, "GameFontNormalSmall", E.TONS.emote, function(self, souris)
			if souris == "RightButton" then
				cliquerDroit(self)
			else
				utiliser(self.element)
			end
		end)
		bouton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		local colonne, ligne = (i - 1) % COLONNES, math.floor((i - 1) / COLONNES)
		bouton:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE + colonne * (LARGEUR_BOUTON + ECART_X), Y.grille - ligne * (HAUTEUR_BOUTON + ECART_Y))
		bouton.etoile = bouton:CreateTexture(nil, "OVERLAY", nil, 1)
		bouton.etoile:SetSize(12, 12)
		bouton.etoile:SetPoint("TOPRIGHT", bouton, "TOPRIGHT", 1, 3)
		if atlasEtoile then bouton.etoile:SetAtlas(atlasEtoile) end
		bouton.etoile:Hide()
		bouton.infobulle = function()
			if not bouton.element then return nil end
			return infobulleDe(bouton.element)
		end
		bouton:Hide()
		fenetre.boutons[i] = bouton
	end
	fenetre.vide = fenetre:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	fenetre.vide:SetPoint("TOP", fenetre, "TOP", 0, Y.grille - 30)
	fenetre.vide:SetWidth(LARGEUR_UTILE - 10)
	fenetre.vide:Hide()

	-- Les pages : deux petites flèches (boutons de la même finition) et « 1 / 8 » entre elles.
	fenetre.precedente = E.CreerBouton(fenetre, 26, 20, "GameFontNormalSmall", E.TONS.emote, function() F.ChangerPage(-1) end)
	fenetre.precedente:SetPoint("TOPLEFT", fenetre, "TOPLEFT", MARGE, Y.pages)
	fenetre.precedente.libelle:SetText("<")
	fenetre.precedente.infobulle = function() return "Page précédente" end
	fenetre.suivante = E.CreerBouton(fenetre, 26, 20, "GameFontNormalSmall", E.TONS.emote, function() F.ChangerPage(1) end)
	fenetre.suivante:SetPoint("TOPRIGHT", fenetre, "TOPRIGHT", -MARGE, Y.pages)
	fenetre.suivante.libelle:SetText(">")
	fenetre.suivante.infobulle = function() return "Page suivante" end
	fenetre.numero = fenetre:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	fenetre.numero:SetPoint("TOP", fenetre, "TOP", 0, Y.pages - 4)

	-- Déplacement à la souris ; la position est gardée par zant, pas par le jeu.
	fenetre:EnableMouse(true)
	fenetre:SetMovable(true)
	fenetre:RegisterForDrag("LeftButton")
	fenetre:SetScript("OnDragStart", function(self) self:StartMoving() end)
	fenetre:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		self:SetUserPlaced(false)
		local memo = F.Reglages().position
		local point, _, pointRelatif, x, y = self:GetPoint(1)
		memo.point, memo.pointRelatif, memo.x, memo.y = point, pointRelatif, x, y
	end)
	fenetre:SetScript("OnUpdate", animer)
	-- Fermée par nous, par Échap (UISpecialFrames) ou par la désactivation : le clavier est rendu,
	-- l'émote personnalisée en cours d'écriture est abandonnée.
	fenetre:SetScript("OnHide", function()
		fenetre.saisie:ClearFocus()
		fermerEditeur()
		E.CacherInfobulle()
		fonduDepuis = nil
		S.Son("fermer")
	end)
end

function F.Ouvrir()
	if not ns.Actif(ID) then
		ns.Dire("fenêtre d'émotes : le module est désactivé (page Réglages).")
		return false
	end
	if not fenetre then creerFenetre() end
	if fenetre:IsShown() then return true end
	recherche = ""
	fenetre.saisie:SetText("")
	fenetre.saisie.invite:Show()
	F.Rafraichir()
	if S.Apparence("animations") then
		fonduDepuis = GetTime()
		fenetre:SetAlpha(0)
	else
		fonduDepuis = nil
		fenetre:SetAlpha(1)
	end
	fenetre:Show()
	S.Son("ouvrir")
	-- Le curseur va dans la recherche à l'image suivante : la touche qui vient d'ouvrir la
	-- fenêtre ne doit pas s'écrire dedans.
	C_Timer.After(0, function()
		if fenetre:IsShown() then fenetre.saisie:SetFocus() end
	end)
	return true
end

function F.Fermer()
	if not fenetre or not fenetre:IsShown() then return end
	fenetre.saisie:ClearFocus()
	fenetre:Hide()
end

function F.Basculer()
	if fenetre and fenetre:IsShown() then
		F.Fermer()
	else
		F.Ouvrir()
	end
end

-- Pour les essais à blanc.
function F.Fenetre() return fenetre end
function F.Editeur() return editeur end
function F.Edition() return edition end
function F.Affichees() return affichees end
function F.Visibles() return visibles() end
function F.Page() return page, nombrePages() end
function F.Animer() if fenetre then animer(fenetre) end end
F.PAR_PAGE = PAR_PAGE

---------------------------------------------------------------------------
-- Cible changée pendant que la fenêtre est ouverte : la ligne « Vers : » suit.
-- PLAYER_TARGET_CHANGED : UnitDocumentation.lua:3976.
---------------------------------------------------------------------------
ns.Ecouter("PLAYER_TARGET_CHANGED", function()
	if not ns.Actif(ID) or not fenetre or not fenetre:IsShown() then return end
	majCible()
end)

---------------------------------------------------------------------------
-- Module et commande
---------------------------------------------------------------------------
ns.Module({
	id = ID,
	titre = "Fenêtre d'émotes",
	description = "Un raccourci (options du jeu, raccourcis, catégorie zant) ou /zant emotes ouvre une petite fenêtre avec les émotes que zant connaît, huit par page : recherche, onglets Action, Classiques, Drôles, Préférées (clic droit) et Mes émotes (tes émotes personnalisées), dernières utilisées en tête. Un clic ou Entrée envoie l'émote, vers ta cible si tu en as une. Rien ne part sans clic ni Entrée.",
	activer = function()
		if not (C_ChatInfo and C_ChatInfo.PerformEmote) then return false, "fonction d'émote absente" end
		F.Reglages()
		F.Perso()
		return true
	end,
	desactiver = function()
		lancement = lancement + 1 -- les émotes encore en attente ne partiront pas
		F.Fermer()
	end,
})

ns.Commande("emotes", function() F.Basculer() end, "/zant emotes : ouvre ou ferme la fenêtre d'émotes (raccourci : options du jeu, catégorie zant)")
