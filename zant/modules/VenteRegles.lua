-- zant, règles de vente : logique pure, aucun appel au jeu. Essayée hors jeu par
-- outils/essais/essai-vente.lua. Vente.lua lit les sacs et applique ces règles.
local _, ns = ...

-- Le jeu garde 12 objets rachetables : au-delà, une vente ne peut plus être annulée.
ns.VENTE_PLAFOND = 12

-- objet    : { itemID = nombre, gris = bool, qualiteInconnue = bool, sansValeur = bool, verrouille = bool }
-- reglages : { gris = bool, garder = { [itemID] = true }, vendre = { [itemID] = true } }
-- Renvoie la décision — "garder" (protégé par la liste), "vendre", ou nil (on n'y touche pas) —,
-- puis la raison en français, puis true si c'est un objet ordinaire (ni gris, ni dans une liste,
-- rien de particulier à en dire dans le journal).
function ns.VenteRaison(objet, reglages)
	local id = objet.itemID
	if not id then return nil, "objet illisible", false end
	-- La liste « garder » passe avant tout le reste.
	if reglages.garder[id] then return "garder", "dans ta liste « garder »", false end
	local listeVendre = reglages.vendre[id] == true
	if not listeVendre and not objet.gris then
		if objet.qualiteInconnue then return nil, "qualité inconnue : le jeu ne dit pas s'il est gris", false end
		return nil, "ni gris, ni dans ta liste « vendre »", true
	end
	local quoi = listeVendre and "dans ta liste « vendre »" or "gris"
	if objet.verrouille then return nil, quoi .. ", mais verrouillé (en cours de déplacement)", false end
	if objet.sansValeur then return nil, quoi .. ", mais sans prix de vente : aucun marchand ne l'achète", false end
	if listeVendre then return "vendre", quoi, false end
	if reglages.gris then return "vendre", quoi, false end
	return nil, "gris, mais la vente des objets gris est coupée", false
end

-- La décision seule.
function ns.VenteDecision(objet, reglages)
	return (ns.VenteRaison(objet, reglages))
end

-- Choisit ce qui sera vendu pendant une visite : au plus `plafond` objets, dans l'ordre des sacs.
-- Renvoie la liste retenue et le nombre d'objets vendables laissés pour la prochaine visite.
function ns.VenteChoisir(objets, reglages, plafond)
	local retenus, restants = {}, 0
	for _, objet in ipairs(objets) do
		if ns.VenteDecision(objet, reglages) == "vendre" then
			if #retenus < plafond then
				retenus[#retenus + 1] = objet
			else
				restants = restants + 1
			end
		end
	end
	return retenus, restants
end

-- Extrait l'itemID d'un lien d'objet (« |Hitem:2589:... ») ou d'un simple nombre. nil sinon.
function ns.VenteItemID(texte)
	if type(texte) ~= "string" then return nil end
	local id = texte:match("item:(%d+)") or texte:match("^%s*(%d+)%s*$")
	return id and tonumber(id) or nil
end

-- Bascule un objet dans la liste `nom` ("garder" ou "vendre"). Un objet n'est jamais dans
-- les deux listes : l'ajouter à l'une le retire de l'autre.
-- Renvoie true s'il vient d'être ajouté, false s'il vient d'être retiré, puis true s'il a été retiré de l'autre liste.
function ns.VenteBasculer(reglages, nom, itemID)
	local autre = (nom == "garder") and "vendre" or "garder"
	if reglages[nom][itemID] then
		reglages[nom][itemID] = nil
		return false, false
	end
	reglages[nom][itemID] = true
	local retireDeLAutre = reglages[autre][itemID] ~= nil
	reglages[autre][itemID] = nil
	return true, retireDeLAutre
end

-- Les itemID d'une liste, triés.
function ns.VenteListe(reglages, nom)
	local ids = {}
	for id in pairs(reglages[nom]) do ids[#ids + 1] = id end
	table.sort(ids)
	return ids
end
