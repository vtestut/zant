-- zant, registre des dépendances : tout ce que zant utilise et qui n'est pas à lui.
-- Source unique : `/zant test` le vérifie en jeu, et un script le vérifiera
-- hors jeu après chaque patch. Toute nouvelle API utilisée s'ajoute ici.
-- `source` : où la chose a été trouvée (code Blizzard de référence, ou addon installé).
local _, ns = ...

ns.dependances = {
	fonctions = {
		{ "CreateFrame", "noyau" },
		{ "UIParent", "fenêtre" },
		{ "UISpecialFrames", "fenêtre", "Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua:21" },
		{ "CallErrorHandler", "noyau", "Blizzard_SharedXMLBase/ErrorUtil.lua:1" },
		{ "InCombatLockdown", "noyau" },
		{ "GetBuildInfo", "noyau", "BuildDocumentation.lua" },
		{ "strtrim", "noyau" },
		{ "date", "noyau" },
		{ "C_AddOns.IsAddOnLoaded", "noyau", "AddOnsDocumentation.lua" },
		{ "C_CVar.GetCVar", "noyau", "CVarDocumentation.lua" },
		{ "C_CVar.SetCVar", "noyau", "CVarDocumentation.lua" },
		{ "C_CVar.GetCVarDefault", "noyau", "CVarDocumentation.lua:66" },
		{ "C_Timer.After", "noyau" },
		{ "SlashCmdList", "noyau" },
		{ "issecretvalue", "chronique, emotes", "Blizzard_EventTrace/Blizzard_EventTrace.lua:796" },
		{ "GetMoney", "vente, chronique", "PlayerScriptDocumentation.lua:642" },
		{ "UnitLevel", "chronique, emotes", "UnitDocumentation.lua:2474" },
		{ "UnitGUID", "chronique, emotes", "UnitDocumentation.lua:1241" },
		-- Vente
		{ "MerchantFrame", "vente", "Blizzard_UIPanels_Game/Mainline/MerchantFrame.xml:94" },
		{ "CanMerchantRepair", "vente", "Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua:988" },
		{ "GetRepairAllCost", "vente", "Blizzard_UIPanels_Game/Mainline/MerchantFrame.lua:961" },
		{ "RepairAllItems", "vente", "Blizzard_StaticPopup_Game/GameDialogDefs.lua:568" },
		{ "GetMoneyString", "vente", "Blizzard_SharedXML/FormattingUtil.lua:72" },
		{ "C_Container.GetContainerNumSlots", "vente", "ContainerDocumentation.lua:313" },
		{ "C_Container.GetContainerItemInfo", "vente", "ContainerDocumentation.lua:192" },
		{ "C_Container.UseContainerItem", "vente", "ContainerDocumentation.lua:584 ; vente marchand ouvert : Scrap/addons/merchant/button.lua:204" },
		{ "C_Item.GetItemInfo", "vente", "ItemDocumentation.lua:626" },
		{ "Enum.ItemQuality.Poor", "vente", "ItemQualitiesDocumentation.lua:13" },
		{ "BACKPACK_CONTAINER", "vente", "Blizzard_FrameXMLBase/Constants.lua:165" },
		{ "NUM_BAG_SLOTS", "vente", "Blizzard_FrameXMLBase/Constants.lua:168" },
		-- Chronique
		{ "GetServerTime", "chronique", "SystemTimeDocumentation.lua:30" },
		{ "GetZoneText", "chronique", "ZoneScriptDocumentation.lua:52" },
		{ "GetSubZoneText", "chronique", "ZoneScriptDocumentation.lua:43" },
		{ "UnitXP", "chronique", "UnitDocumentation.lua:3474" },
		{ "IsInInstance", "chronique", "InstanceDocumentation.lua:170" },
		{ "GetInstanceInfo", "chronique", "InstanceDocumentation.lua:103" },
		{ "Screenshot", "chronique", "ClientDocumentation.lua:95 ; sonde du 22/11/2026" },
		{ "C_Item.GetItemQualityByID", "chronique, sources, vente", "ItemDocumentation.lua:906" },
		-- 0.5.2
		{ "C_Item.IsItemDataCachedByID", "sources", "ItemDocumentation.lua:1520" },
		{ "C_Item.RequestLoadItemDataByID", "sources", "ItemDocumentation.lua:1710 ; Blizzard_ObjectAPI/Mainline/AsyncCallbackSystem.lua:18" },
		{ "INVSLOT_FIRST_EQUIPPED", "sources", "Blizzard_FrameXMLBase/Constants.lua:136" },
		{ "INVSLOT_LAST_EQUIPPED", "sources", "Blizzard_FrameXMLBase/Constants.lua:155" },
		{ "Enum.ItemClass.Questitem", "sources", "ItemConstantsDocumentation.lua:288" },
		{ "GameTooltip.SetOwner", "situations", "Blizzard_SharedXML/SharedTooltipTemplates.lua:88 ; crochet : Blizzard_PTRFeedback/Blizzard_PTRFeedback_Tooltips.lua:30" },
		-- 0.6.0 : toutes résolues avec test d'existence dans le code (une absence coupe une fonction, pas le module)
		{ "GetProfessions", "accueil, personnages", "Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:21" },
		{ "GetProfessionInfo", "accueil, personnages", "Blizzard_ProfessionsBook/Camelot/Blizzard_ProfessionsBook.lua:55" },
		{ "C_QuestLog.GetNumQuestLogEntries", "accueil", "QuestLogDocumentation.lua:303 ; Blizzard_UIPanels_Game/Camelot/QuestMapFrameUtils.lua:16" },
		{ "C_QuestLog.GetInfo", "accueil", "QuestLogDocumentation.lua:191" },
		{ "C_QuestLog.IsComplete", "accueil", "QuestLogDocumentation.lua:734" },
		{ "C_QuestLog.GetQuestTagInfo", "chronique", "QuestLogDocumentation.lua:525" },
		{ "C_QuestLog.GetTitleForQuestID", "chronique", "QuestLogDocumentation.lua:668" },
		{ "C_Map.GetBestMapForUnit", "chronique, fenêtre", "MapDocumentation.lua:49" },
		{ "C_Map.GetPlayerMapPosition", "chronique", "MapDocumentation.lua:437" },
		{ "C_Map.GetMapArtLayers", "fenêtre", "MapDocumentation.lua:152" },
		{ "C_Map.GetMapArtLayerTextures", "fenêtre", "MapDocumentation.lua:135" },
		{ "GetAchievementInfo", "chronique", "Blizzard_Statistics/Camelot/StatisticsFrame.lua:123" },
		{ "C_SkillInfo.GetNumSkillLines", "chronique", "SkillInfoDocumentation.lua:41" },
		{ "C_SkillInfo.GetSkillLineInfo", "chronique", "SkillInfoDocumentation.lua:59" },
		{ "GetRealmName", "personnages", "ConnectionDocumentation.lua:69" },
		{ "UnitRace", "personnages", "UnitDocumentation.lua:2925" },
		{ "UnitFactionGroup", "personnages", "UnitDocumentation.lua:1207" },
		{ "GetXPExhaustion", "personnages", "PlayerScriptDocumentation.lua:1168" },
		{ "GetAverageItemLevel", "personnages", "Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:1384" },
		{ "PlaySound", "fenêtre", "SoundDocumentation.lua:52 ; Blizzard_FrameXML/Timer.lua:328" },
		{ "SOUNDKIT.IG_CHARACTER_INFO_OPEN", "fenêtre", "Blizzard_SharedXML/Mainline/SoundKitConstants.lua:36" },
		{ "SOUNDKIT.IG_CHARACTER_INFO_CLOSE", "fenêtre", "Blizzard_SharedXML/Mainline/SoundKitConstants.lua:37" },
		{ "SOUNDKIT.IG_CHARACTER_INFO_TAB", "fenêtre", "Blizzard_SharedXML/Mainline/SoundKitConstants.lua:38" },
		{ "SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON", "fenêtre", "Blizzard_SharedXML/Mainline/SoundKitConstants.lua:48" },
		{ "SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF", "fenêtre", "Blizzard_SharedXML/Mainline/SoundKitConstants.lua:49" },
		{ "CreateColor", "fenêtre", "Blizzard_SharedXMLBase/Color.lua:3" },
		-- 0.6.1 : facultatives elles aussi
		{ "IsInRaid", "emotes", "Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:597" },
		{ "UnitIsGroupLeader", "emotes", "UnitDocumentation.lua:2039" },
		{ "UnitOnTaxi", "situations, accueil", "UnitDocumentation.lua:2570" },
		{ "C_PlayerInfo.GetDisplayID", "accueil", "Blizzard_SharedXMLBase/ModelSceneUtil.lua:23-41" },
		{ "CLASS_ICON_TCOORDS", "personnages", "Blizzard_SharedXML/SharedConstants.lua:27" },
		{ "LOOT_ITEM_SELF", "chronique, emotes", "texte du client ; SBF/Core.lua:1913" },
		{ "LOOT_ITEM_SELF_MULTIPLE", "chronique", "texte du client ; pas de preuve écrite (RunLog.lua:176 de Dungeon Journal ne cite que LOOT_ITEM_SELF) : /zant test tranche" },
		-- Pages Accueil, Chronique, Économie
		{ "UnitXPMax", "accueil", "UnitDocumentation.lua:3489" },
		{ "GetInventoryItemDurability", "accueil", "Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:1598" },
		{ "C_Container.GetContainerNumFreeSlots", "accueil", "ContainerDocumentation.lua:297" },
		-- Pêche
		{ "C_SpellBook.IsSpellKnown", "peche", "SpellBookDocumentation.lua:738" },
		{ "C_Item.GetItemInfoInstant", "peche, sources", "ItemDocumentation.lua:659" },
		{ "Enum.ItemClass.Weapon", "peche", "ItemConstantsDocumentation.lua:278" },
		{ "Enum.ItemWeaponSubclass.Fishingpole", "peche", "ItemConstantsDocumentation.lua:645" },
		{ "GetInventoryItemID", "peche, sources", "Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:1809" },
		{ "INVSLOT_MAINHAND", "peche", "Blizzard_FrameXMLBase/Constants.lua:151" },
		{ "GetBindingKey", "peche", "Blizzard_ActionBar/Shared/ActionButton.lua:499 ; sonde" },
		{ "SetOverrideBindingClick", "peche", "Blizzard_GamepadSharedUtility/InputBindingStack/InputButtonBinding.lua:28" },
		{ "SetOverrideBinding", "peche", "Blizzard_GamepadSharedUtility/InputBindingStack/InputActionBinding.lua:22" },
		{ "ClearOverrideBindings", "peche", "Blizzard_RestrictedAddOnEnvironment/RestrictedFrames.lua:538" },
		{ "IsKeyDown", "peche", "InputDocumentation.lua:115" },
		{ "IsMounted", "peche", "PlayerScriptDocumentation.lua:1399" },
		{ "IsPlayerMoving", "peche", "PlayerScriptDocumentation.lua:1453" },
		{ "IsSwimming", "peche", "UnitDocumentation.lua:465" },
		{ "UnitAffectingCombat", "peche", "UnitDocumentation.lua:614" },
		{ "IsFishingLoot", "peche", "Blizzard_UIPanels_Game/Mainline/LootFrame.lua:138" },
		{ "GetNumLootItems", "peche", "Blizzard_UIPanels_Game/Mainline/LootFrame.lua:227" },
		{ "LootSlot", "peche", "Blizzard_UIPanels_Game/Mainline/LootFrame.lua:84" },
		-- Boutons de minimap (LibStub et LibDBIcon sont facultatifs : non déclarés ici)
		{ "hooksecurefunc", "minimap", "Blizzard_Gamepad/UI/ConsoleHUD/ConsoleTemplates.lua:89" },
		{ "Minimap", "minimap", "Blizzard_Minimap/Mainline/Minimap.xml:56" },
		-- Situations et voile (GetCameraZoom n'est connue que par Max_Camera_Distance/Functions.lua:2835 :
		-- le module teste son existence et s'en passe ; elle n'est donc pas déclarée ici)
		{ "WorldFrame", "situations", "Blizzard_Commentator/FadeToBlack.xml:4" },
		{ "ToggleAutoRun", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:83 ; sonde Q17" },
		{ "StartAutoRun", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:86" },
		{ "StopAutoRun", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:89" },
		{ "StaticPopup_Show", "situations", "Blizzard_StaticPopup/StaticPopup.lua:309" },
		{ "GetMouseFoci", "situations", "InputDocumentation.lua:64" },
		{ "IsResting", "situations, emotes", "PlayerScriptDocumentation.lua:1471" },
		{ "UnitIsAFK", "situations", "UnitDocumentation.lua:1778" },
		{ "GetShapeshiftForm", "situations", "Blizzard_UIPanels_Game/Camelot/PaperDollFrameStats.lua:683 ; sonde" },
		{ "CameraZoomIn", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:1422" },
		{ "CameraZoomOut", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:1429" },
		{ "ShowUIPanel", "situations", "Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua:871" },
		-- Émotes
		{ "C_ChatInfo.PerformEmote", "emotes", "ChatInfoDocumentation.lua:451" },
		{ "C_ChatInfo.SendChatMessage", "emotesFenetre", "ChatInfoDocumentation.lua:564 ; Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua:319" },
		{ "GetTime", "emotes" },
		{ "UnitName", "emotes, fenêtre", "UnitDocumentation.lua:2489" },
		{ "UnitExists", "emotes", "UnitDocumentation.lua:1192" },
		{ "UnitIsPlayer", "emotes", "UnitDocumentation.lua:2271" },
		{ "UnitIsUnit", "emotes", "UnitDocumentation.lua:2410" },
		{ "UnitIsDeadOrGhost", "emotes", "UnitDocumentation.lua:1931" },
		{ "ERR_TRADE_COMPLETE", "emotes", "texte du client ; ForeverGoalTracker/Core.lua:15337" },
		-- 0.4.0 : pêche (canne et arme)
		{ "GetInventoryItemLink", "peche", "Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:1223" },
		{ "INVSLOT_OFFHAND", "peche", "Blizzard_FrameXMLBase/Constants.lua:152" },
		{ "SLASH_EQUIP1", "peche", "Blizzard_ChatFrameBase/Mainline/ChatFrameUtilOverrides.lua:30 ; commande : Shared/SlashCommands.lua:420-426" },
		{ "SLASH_EQUIP_TO_SLOT1", "peche", "texte du client ; commande : Blizzard_ChatFrameBase/Shared/SlashCommands.lua:23 et 428-445" },
		-- 0.4.0 : boutons de minimap
		{ "GameTooltip", "minimap, sources, fenêtre, situations", "Blizzard_GameTooltip/Mainline/GameTooltip.xml:249" },
		{ "AddonCompartmentFrame", "minimap", "Blizzard_Minimap/Camelot/AddonCompartment.xml:3" },
		{ "MinimapBackdrop", "minimap", "Blizzard_Minimap/Mainline/Minimap.xml:101" },
		-- 0.4.0 : infobulles et sacs
		{ "C_AddOns.GetAddOnMetadata", "sources", "AddOnsDocumentation.lua:165 ; Blizzard_AddOnList/AddonList.lua:390" },
		-- 0.4.0 : mode cinéma
		{ "SetView", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:1445" },
		{ "SaveView", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:1460" },
		{ "ResetView", "situations", "Blizzard_FrameXML/Bindings_Camelot.xml:1475" },
		{ "CHAT_FRAMES", "situations", "Blizzard_ChatFrameBase/Mainline/FloatingChatFrame.lua:66, 93" },
		{ "ChatFrameUtil.ActivateChat", "situations", "Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:531" },
		{ "ChatFrameUtil.GetActiveWindow", "situations", "Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua:511" },
		{ "MinimapCluster", "situations", "Blizzard_Minimap/Mainline/Minimap.xml:3" },
		-- 0.4.0 : fenêtre et style (décor facultatif : repli uni si absent)
		{ "UnitClass", "fenêtre", "UnitDocumentation.lua:911" },
		{ "RAID_CLASS_COLORS", "fenêtre", "Blizzard_SharedXML/ClassColors.lua:1" },
		{ "SetPortraitTexture", "fenêtre, emotes", "UnitDocumentation.lua:572 ; Blizzard_UIPanels_Game/Camelot/CharacterFrame.lua:150" },
		{ "C_Texture.GetAtlasInfo", "fenêtre", "TextureUtilsDocumentation.lua:75" },
		{ "C_Spell.GetSpellTexture", "fenêtre", "SpellDocumentation.lua:595" },
		{ "C_Item.GetItemIconByID", "accueil, chronique", "ItemDocumentation.lua:611" },
		{ "GetXPExhaustion", "accueil", "PlayerScriptDocumentation.lua:1168 ; Blizzard_StatusTrackingBar/Shared/ExpBar.lua:128" },
		-- 0.4.1
		{ "GetCursorPosition", "accueil, minimap", "Blizzard_SharedXML/Mainline/ModelFrames.lua:31" },
		{ "C_AddOns.GetNumAddOns", "minimap", "AddOnsDocumentation.lua:256 ; Blizzard_Minimap/Mainline/AddonCompartment.lua:104" },
		{ "C_AddOns.GetAddOnInfo", "minimap", "AddOnsDocumentation.lua:114 ; Blizzard_Minimap/Mainline/AddonCompartment.lua:107" },
		{ "MenuInputContext.MouseButton", "minimap", "Blizzard_Menu/MenuConstants.lua:34" },
		-- 0.5.0 : options des addons et raccourcis
		{ "SettingsPanel", "options", "Blizzard_Settings_Shared/Blizzard_SettingsPanel.xml:4 ; GetAllCategories :813-815, GetLayout :774-776 (.lua)" },
		{ "Settings.OpenToCategory", "options, raccourcis", "Blizzard_Settings_Shared/Blizzard_Settings.lua:144-146 ; SettingsUtilDocumentation.lua:15-24" },
		{ "Settings.CategorySet.AddOns", "options", "Blizzard_Settings_Shared/Blizzard_Settings.lua:24 ; Blizzard_Category.lua:76-78" },
		{ "SettingsLayoutMixin.LayoutType", "options", "Blizzard_Settings_Shared/Blizzard_SettingsLayouts.lua:3, 9-11, 69-71" },
		{ "GetNumBindings", "raccourcis", "Blizzard_SettingsDefinitions_Frame/Keybindings.lua:24" },
		{ "GetBinding", "raccourcis", "Blizzard_SettingsDefinitions_Frame/Keybindings.lua:25" },
		{ "GetBindingAction", "raccourcis, emotesFenetre", "Blizzard_Settings_Shared/Blizzard_Keybindings.lua:127" },
		{ "GetBindingText", "raccourcis", "Blizzard_Settings_Shared/Blizzard_Keybindings.lua:419" },
		{ "SetBinding", "raccourcis", "Blizzard_Settings_Shared/Blizzard_Keybindings.lua:167 ; KeepOrToss/Sheets.lua:699-705" },
		{ "SaveBindings", "raccourcis", "Blizzard_Settings_Shared/Blizzard_Keybindings.lua:144" },
		{ "GetCurrentBindingSet", "raccourcis", "Blizzard_Settings_Shared/Blizzard_Keybindings.lua:144" },
		{ "C_KeyBindings.GetBindingContextForAction", "raccourcis", "KeyBindingsDocumentation.lua:49" },
		{ "IsAltKeyDown", "raccourcis", "InputDocumentation.lua:88" },
		{ "IsControlKeyDown", "raccourcis", "InputDocumentation.lua:97" },
		{ "IsShiftKeyDown", "raccourcis", "InputDocumentation.lua:236" },
		{ "IsMetaKeyDown", "raccourcis", "InputDocumentation.lua:167" },
	},
	evenements = {
		{ "ADDON_LOADED", "noyau" },
		{ "PLAYER_LOGIN", "noyau" },
		{ "PLAYER_ENTERING_WORLD", "noyau" },
		{ "PLAYER_REGEN_ENABLED", "noyau" },
		{ "CVAR_UPDATE", "noyau", "ConsoleDocumentation.lua:176" },
		{ "UNIT_SPELLCAST_CHANNEL_START", "peche", "UnitDocumentation.lua:4615" },
		{ "UNIT_SPELLCAST_CHANNEL_STOP", "peche", "UnitDocumentation.lua:4629" },
		{ "LOOT_READY", "peche", "LootDocumentation.lua:231" },
		{ "LOOT_CLOSED", "peche", "LootDocumentation.lua:189" },
		{ "UPDATE_BINDINGS", "peche", "KeyBindingsDocumentation.lua:177" },
		{ "SPELLS_CHANGED", "peche", "SpellBookDocumentation.lua:968" },
		{ "PLAYER_REGEN_DISABLED", "peche", "UnitDocumentation.lua:3887" },		{ "PLAYER_STOPPED_MOVING", "situations", "UnitDocumentation.lua:3964 ; sonde" },
		{ "PLAYER_STARTED_MOVING", "situations", "UnitDocumentation.lua:3946" },
		{ "PLAYER_UPDATE_RESTING", "situations", "UnitDocumentation.lua:3992 ; sonde" },
		{ "PLAYER_FLAGS_CHANGED", "situations", "UnitDocumentation.lua:3782 ; sonde" },
		{ "PLAYER_MOUNT_DISPLAY_CHANGED", "situations", "UnitDocumentation.lua:3861" },
		{ "UPDATE_SHAPESHIFT_FORM", "situations", "SpellBookDocumentation.lua:992 ; sonde" },
		{ "GLOBAL_MOUSE_DOWN", "situations", "SystemDocumentation.lua:66" },
		{ "MERCHANT_SHOW", "vente", "MerchantFrameDocumentation.lua:112" },
		{ "PLAYER_MONEY", "chronique, accueil, personnages", "CurrencyInfoDocumentation.lua:637" },
		-- 0.6.0
		{ "QUEST_LOG_UPDATE", "accueil", "QuestLogDocumentation.lua:1373" },
		{ "SKILL_LINES_CHANGED", "accueil, chronique, personnages", "SkillInfoDocumentation.lua:105" },
		{ "UPDATE_INVENTORY_DURABILITY", "accueil", "PaperDollInfoDocumentation.lua:444" },
		{ "BAG_UPDATE_DELAYED", "accueil", "ContainerDocumentation.lua:677" },
		{ "SCREENSHOT_SUCCEEDED", "chronique", "VideoDocumentation.lua:179" },
		{ "ACHIEVEMENT_EARNED", "chronique", "AchievementInfoDocumentation.lua:96" },
		{ "QUEST_TURNED_IN", "chronique", "QuestLogDocumentation.lua:1396" },
		{ "UPDATE_EXHAUSTION", "personnages", "UnitDocumentation.lua:4913" },
		{ "PLAYER_AVG_ITEM_LEVEL_UPDATE", "personnages", "PaperDollInfoDocumentation.lua:380" },
		{ "TIME_PLAYED_MSG", "personnages", "SystemDocumentation.lua:218" },
		{ "PLAYER_XP_UPDATE", "chronique", "UnitDocumentation.lua:3998" },
		{ "PLAYER_LEAVING_WORLD", "chronique", "SystemDocumentation.lua:147" },
		{ "MERCHANT_CLOSED", "vente", "MerchantFrameDocumentation.lua:96" },
		{ "PLAYER_LEVEL_UP", "chronique, emotes", "UnitDocumentation.lua:3832" },
		{ "PLAYER_DEAD", "chronique, emotes", "DeathInfoDocumentation.lua:131" },
		{ "ENCOUNTER_END", "chronique, emotes", "EncounterInfoDocumentation.lua:40" },
		{ "CHAT_MSG_LOOT", "chronique", "ChatInfoDocumentation.lua:1816" },
		{ "ZONE_CHANGED_NEW_AREA", "chronique", "MapDocumentation.lua:665" },
		{ "PLAYER_LOGOUT", "chronique, branchements", "SystemDocumentation.lua:159" },
		{ "CHAT_MSG_TEXT_EMOTE", "emotes", "ChatInfoDocumentation.lua:2510" },
		{ "RESURRECT_REQUEST", "emotes", "DeathInfoDocumentation.lua:163" },
		{ "PLAYER_ALIVE", "emotes", "DeathInfoDocumentation.lua:125" },
		{ "PLAYER_UNGHOST", "emotes", "DeathInfoDocumentation.lua:147" },
		{ "TRADE_SHOW", "emotes", "TradeInfoDocumentation.lua:143" },
		{ "UI_INFO_MESSAGE", "emotes", "SystemDocumentation.lua:251" },
		{ "GROUP_ROSTER_UPDATE", "emotes", "PartyInfoDocumentation.lua:680" },
		{ "UNIT_LEVEL", "emotes", "UnitDocumentation.lua:4353" },
		{ "UNIT_AURA", "emotes", "UnitAuraDocumentation.lua:647" },
		{ "PLAYER_EQUIPMENT_CHANGED", "peche, accueil", "PaperDollInfoDocumentation.lua:386 ; Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:2055" },
		{ "ITEM_DATA_LOAD_RESULT", "sources", "ItemDocumentation.lua:1857" },
		{ "UNIT_MODEL_CHANGED", "accueil", "UnitDocumentation.lua:4420 ; Blizzard_UIPanels_Game/Camelot/PaperDollFrame.lua:412" },
		{ "PLAYER_SOFT_INTERACT_CHANGED", "peche", "UnitDocumentation.lua:3911 ; Blizzard_NamePlates/Blizzard_NamePlates.lua:19" },
		-- 0.4.0 : mode cinéma, réveil du chat (ChatInfoDocumentation.lua, ligne indiquée)
		{ "CHAT_MSG_CHANNEL", "situations", "1172" }, { "CHAT_MSG_WHISPER", "situations", "2594" },
		{ "CHAT_MSG_BN_WHISPER", "situations", "1088" }, { "CHAT_MSG_PARTY", "situations", "2066" },
		{ "CHAT_MSG_PARTY_LEADER", "situations", "2094" }, { "CHAT_MSG_RAID", "situations", "2231" },
		{ "CHAT_MSG_RAID_LEADER", "situations", "2315" }, { "CHAT_MSG_RAID_WARNING", "situations", "2343" },
		{ "CHAT_MSG_INSTANCE_CHAT", "situations", "1760" }, { "CHAT_MSG_INSTANCE_CHAT_LEADER", "situations", "1788" },
		{ "CHAT_MSG_GUILD", "situations", "1623" }, { "CHAT_MSG_OFFICER", "situations", "2010" },
		{ "CHAT_MSG_SAY", "situations", "2398" }, { "CHAT_MSG_YELL", "situations", "2650" },
		{ "CHAT_MSG_EMOTE", "situations", "1568" }, { "CHAT_MSG_MONSTER_SAY", "situations", "1926" },
		{ "CHAT_MSG_MONSTER_YELL", "situations", "1982" }, { "CHAT_MSG_MONSTER_EMOTE", "situations", "1870" },
		{ "CHAT_MSG_MONSTER_WHISPER", "situations", "1954" }, { "CHAT_MSG_MONSTER_PARTY", "situations", "1898" },
		{ "CHAT_MSG_RAID_BOSS_EMOTE", "situations", "2259" }, { "CHAT_MSG_RAID_BOSS_WHISPER", "situations", "2287" },
		{ "CHAT_MSG_MONEY", "situations", "1843" }, { "CHAT_MSG_CURRENCY", "situations", "1513" },
		{ "CHAT_MSG_SYSTEM", "situations", "2454" }, { "CHAT_MSG_SKILL", "situations", "2426" },
		{ "CHAT_MSG_COMBAT_XP_GAIN", "situations", "1458" }, { "CHAT_MSG_COMBAT_FACTION_CHANGE", "situations", "1377" },
		{ "CHAT_MSG_COMBAT_HONOR_GAIN", "situations", "1404" },
		-- Mode cinéma : une fenêtre s'ouvre, une cinématique commence (Situations.lua, FENETRES et
		-- TOUT_REND). Enregistrés au chargement du fichier : un seul qui disparaît et le module ne
		-- se charge plus. MERCHANT_SHOW, TRADE_SHOW et RESURRECT_REQUEST sont déjà plus haut.
		{ "PLAYER_INTERACTION_MANAGER_FRAME_SHOW", "situations", "PlayerInteractionManagerDocumentation.lua:113" },
		{ "GOSSIP_SHOW", "situations", "GossipInfoDocumentation.lua:277" },
		{ "QUEST_DETAIL", "situations", "QuestLogDocumentation.lua:1349" },
		{ "QUEST_GREETING", "situations", "QuestOfferDocumentation.lua:85" },
		{ "QUEST_PROGRESS", "situations", "QuestOfferDocumentation.lua:97" },
		{ "QUEST_COMPLETE", "situations", "QuestLogDocumentation.lua:1332" },
		{ "LOOT_OPENED", "situations", "LootDocumentation.lua:220" },
		{ "START_LOOT_ROLL", "situations", "LootDocumentation.lua:408" },
		{ "MAIL_SHOW", "situations", "MailInfoDocumentation.lua:148" },
		{ "TAXIMAP_OPENED", "situations", "TaxiMapDocumentation.lua:76" },
		{ "CONFIRM_SUMMON", "situations", "UnitDocumentation.lua:3587" },
		{ "READY_CHECK", "situations", "PartyInfoDocumentation.lua:841" },
		{ "PARTY_INVITE_REQUEST", "situations", "PartyInfoDocumentation.lua:767" },
		{ "DUEL_REQUESTED", "situations", "DuelInfoDocumentation.lua:35" },
		{ "CINEMATIC_START", "situations", "CinematicDocumentation.lua:76" },
		{ "PLAY_MOVIE", "situations", "CinematicDocumentation.lua:99" },
		-- 0.6.2 : fenêtre d'émotes
		{ "PLAYER_TARGET_CHANGED", "emotesFenetre", "UnitDocumentation.lua:3976" },
	},
	cvars = {
		{ "cameraDistanceMaxZoomFactor", "camera", "sonde du 22/11/2026 : accepte 2.6" },
		{ "outlineModeShowLootEffectWhenDisabled", "etincelles", "ForeverLootSparkles/ForeverLootSparkles.lua:8-10" },
		{ "test_cameraOverShoulder", "situations", "sonde Q3 : écriture acceptée, avertissement affiché" },
		{ "ActionButtonUseKeyDown", "peche", "Blizzard_FrameXML/SecureTemplates.lua:792-826 ; sonde : vaut 1" },
		{ "SoftTargetInteract", "peche", "Blizzard_Gamepad/Core.lua:26 ; sonde" },
		{ "SoftTargetInteractRange", "peche", "Blizzard_Gamepad/Core.lua:27 ; sonde" },
		{ "Sound_MusicVolume", "peche", "Blizzard_SettingsDefinitions_Shared/Audio.lua:526" },
		{ "Sound_SFXVolume", "peche", "Blizzard_SettingsDefinitions_Shared/Audio.lua:530" },
		{ "Sound_AmbienceVolume", "peche", "Blizzard_SettingsDefinitions_Shared/Audio.lua:534" },
		{ "Sound_EnableSFX", "peche", "Blizzard_SettingsDefinitions_Shared/Audio.lua:567" },
		{ "cameraSmoothStyle", "situations", "Blizzard_SettingsDefinitions_Frame/Controls.lua:212 ; 0 = jamais : 209" },
		{ "rotateMinimap", "carte", "Blizzard_Minimap/Camelot/Minimap.lua:21,32,96" },
		{ "mapFade", "carte", "Blizzard_WorldMap/Blizzard_WorldMap.lua:389" },
		{ "SoftTargetInteractArc", "peche", "Blizzard_Gamepad/Core.lua:31 ; lue pour le relevé seulement" },
		{ "CameraKeepCharacterCentered", "situations", "Blizzard_SettingsDefinitions_Frame/Accessibility.lua:56 ; Max_Camera_Distance/Functions.lua:3036" },
		{ "CameraReduceUnexpectedMovement", "situations", "Blizzard_SettingsDefinitions_Frame/Accessibility.lua:57" },
	},
	modeles = {
		{ "DefaultPanelTemplate", "fenêtre", "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:528" },
		{ "UIPanelCloseButtonDefaultAnchors", "fenêtre", "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:153" },
		{ "UIPanelButtonTemplate", "fenêtre", "Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml:315" },
		{ "SecureActionButtonTemplate", "peche", "Blizzard_FrameXML/SecureTemplates.xml:4" },
		{ "InputBoxTemplate", "options, emotesFenetre", "Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml:70" },
		-- BackdropTemplate (interrupteur commun) est facultatif : repli sur un liseré uni, donc non déclaré.
	},
}

-- Résout "A.B.C" depuis les globales, sans jamais lever d'erreur.
function ns.Resoudre(chemin)
	local noeud = _G
	for partie in chemin:gmatch("[^%.]+") do
		if type(noeud) ~= "table" then return nil end
		noeud = noeud[partie]
	end
	return noeud
end

local cadreEssai

-- Vérifie en jeu que chaque dépendance existe. Résultat affiché et enregistré.
function ns.Autotest(silencieux)
	local manquants, total = {}, 0
	for _, entree in ipairs(ns.dependances.fonctions) do
		total = total + 1
		if ns.Resoudre(entree[1]) == nil then manquants[#manquants + 1] = "fonction " .. entree[1] .. " (" .. entree[2] .. ")" end
	end
	cadreEssai = cadreEssai or CreateFrame("Frame")
	for _, entree in ipairs(ns.dependances.evenements) do
		total = total + 1
		-- Enregistrer un événement inconnu lève une erreur : pcall est ici l'instrument de mesure.
		-- Elle rend aussi « registered » (SimpleFrameAPIDocumentation.lua:1019-1033) : un refus sans erreur compte.
		local sansErreur, enregistre = pcall(cadreEssai.RegisterEvent, cadreEssai, entree[1])
		if not sansErreur or enregistre == false then
			manquants[#manquants + 1] = "événement " .. entree[1] .. " (" .. entree[2] .. ")"
		end
	end
	cadreEssai:UnregisterAllEvents()
	for _, entree in ipairs(ns.dependances.cvars) do
		total = total + 1
		if C_CVar.GetCVar(entree[1]) == nil then manquants[#manquants + 1] = "réglage " .. entree[1] .. " (" .. entree[2] .. ")" end
	end
	local version, build = GetBuildInfo()
	ZantDB.test = {
		date = date("%d/%m/%Y %H:%M:%S"), build = version .. "." .. build,
		total = total, manquants = manquants, diag = ns.Diagnostic(true),
	}
	if not silencieux then
		if #manquants == 0 then
			ns.Dire("autotest : " .. total .. " dépendances vérifiées, tout est là.")
		else
			ns.Dire("autotest : " .. #manquants .. " dépendance(s) manquante(s) sur " .. total .. " :")
			for _, ligne in ipairs(manquants) do ns.Dire("  " .. ligne) end
		end
	end
	return manquants, total
end
