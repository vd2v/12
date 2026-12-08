#include <amxmodx>
#include <amxmisc>
#include <cstrike>
#include <sqlx>
#include <reapi>

#pragma semicolon 1

#define PLUGIN  "Biohazard Zombie Escape: Core + RPG"
#define VERSION "2.1-rev3"
#define AUTHOR  "BioZE Team"

#define DB_SCHEMA_VERSION 2
#define MAX_INV_SLOTS     16
#define MAX_ACH_COUNT     8
#define MAX_QUEST_COUNT   6
#define MAX_NAMED_TRIGS   16

#define INFECT_CD 2.0
#define KILL_CD   2.0
#define ESCAPE_CD 3.0
#define QUEST_CD  1.0

enum _:RoundState {
    RS_WAITING = 0,
    RS_COUNTDOWN,
    RS_ACTIVE,
    RS_ENDED
};

enum _:ZombieClassId {
    ZCLASS_STALKER = 0,
    ZCLASS_TANK,
    ZCLASS_GONOME,
    ZCLASS_SLUM,
    ZCLASS_VIP_HUNTER
};

enum _:AchId {
    ACH_INFECT_1 = 0,
    ACH_INFECT_25,
    ACH_ESCAPE_1,
    ACH_ESCAPE_15,
    ACH_KILL_10,
    ACH_LVL_10,
    ACH_LVL_50,
    ACH_PRESTIGE_1
};

enum _:QuestId {
    Q_DAILY_INFECT = 0,
    Q_DAILY_ESCAPE,
    Q_DAILY_ROUNDS,
    Q_WEEKLY_INFECT,
    Q_WEEKLY_ESCAPE,
    Q_WEEKLY_ROUNDS
};

enum _:PlayerData {
    PD_XP = 0,
    PD_LEVEL,
    PD_PRESTIGE,
    PD_COINS,
    PD_ESCAPES,
    PD_INFECTIONS,
    PD_KILLS,
    PD_ROUNDS,
    PD_ROUND_INF,
    PD_ZCLASS,
    PD_ARMOR_HP,
    PD_HAS_NVG,
    PD_NVG_ON,
    PD_MEDKITS,
    PD_XP_BOOST_ITEMS,
    PD_XP_BOOST_ACTIVE,
    PD_XP_BOOST_USES,
    PD_VIP_TYPE,      // 0 = РЅРµС‚, 1 = 7Рґ, 2 = 30Рґ, 3 = РЅР°РІСЃРµРіРґР°
    PD_VIP_EXPIRES,   // unix timestamp (0 РґР»СЏ РЅР°РІСЃРµРіРґР°)
    PD_SESSION_ID,
    PD_ROUND_ESCAPED,
    PD_ROUND_PLAYED,
    PD_DIRTY
};

new const g_szZClassName[ZombieClassId][] = {
    "РЎС‚Р°Р»РєРµСЂ",
    "РўР°РЅРє / РҐР°Р»Рє",
    "Р“РѕРЅРѕРј",
    "РЎР»Р°Рј",
    "VIP РћС…РѕС‚РЅРёРє"
};

new const g_iZClassReqLvl[ZombieClassId] = { 1, 1, 1, 1, 1 };
new const bool:g_bZClassVipOnly[ZombieClassId] = { false, false, false, false, true };

new const g_szRanks[][] = {
    "РќРѕРІРѕР±СЂР°РЅРµС†",       // 1-2
    "Р СЏРґРѕРІРѕР№",          // 3-5
    "Р•С„СЂРµР№С‚РѕСЂ",         // 6-8
    "РњР». СЃРµСЂР¶Р°РЅС‚",      // 9-12
    "РЎРµСЂР¶Р°РЅС‚",          // 13-16
    "РЎС‚. СЃРµСЂР¶Р°РЅС‚",      // 17-20
    "РЎС‚Р°СЂС€РёРЅР°",         // 21-24
    "РџСЂР°РїРѕСЂС‰РёРє",        // 25-28
    "Р›РµР№С‚РµРЅР°РЅС‚",        // 29-32
    "РЎС‚. Р»РµР№С‚РµРЅР°РЅС‚",    // 33-36
    "РљР°РїРёС‚Р°РЅ",          // 37-40
    "РњР°Р№РѕСЂ",            // 41-44
    "РџРѕРґРїРѕР»РєРѕРІРЅРёРє",     // 45-47
    "РџРѕР»РєРѕРІРЅРёРє",        // 48-49
    "Р“РµРЅРµСЂР°Р»"           // 50
};

new const g_szAchTitle[MAX_ACH_COUNT][] = {
    "РџРµСЂРІРѕРµ Р·Р°СЂР°Р¶РµРЅРёРµ",
    "РќРѕСЃРёС‚РµР»СЊ РІРёСЂСѓСЃР° (25 Р·Р°СЂР°Р¶РµРЅРёР№)",
    "РџРµСЂРІС‹Р№ РїРѕР±РµРі",
    "Р’РµС‚РµСЂР°РЅ СЌРІР°РєСѓР°С†РёРё (15 РїРѕР±РµРіРѕРІ)",
    "РћС…РѕС‚РЅРёРє РЅР° Р·РѕРјР±Рё (10 СѓР±РёР№СЃС‚РІ)",
    "РћРїС‹С‚РЅС‹Р№ Р±РѕРµС† (10 СѓСЂ.)",
    "Р›РµРіРµРЅРґР° СЃРµРєС‚РѕСЂР° (50 СѓСЂ.)",
    "РќРѕРІС‹Р№ РІРёС‚РѕРє (1-Р№ РїСЂРµСЃС‚РёР¶)"
};

new const g_iAchTarget[MAX_ACH_COUNT] = { 1, 25, 1, 15, 10, 10, 50, 1 };
new const g_iAchXpReward[MAX_ACH_COUNT] = { 3, 8, 5, 10, 8, 10, 25, 15 };
new const g_iAchCoinReward[MAX_ACH_COUNT] = { 15, 40, 20, 60, 40, 75, 250, 150 };

new const g_szQuestTitle[MAX_QUEST_COUNT][] = {
    "[Р”РµРЅСЊ] Р—Р°СЂР°Р·РёС‚СЊ 5 РёРіСЂРѕРєРѕРІ",
    "[Р”РµРЅСЊ] РЎРѕРІРµСЂС€РёС‚СЊ 2 РїРѕР±РµРіР°",
    "[Р”РµРЅСЊ] РЎС‹РіСЂР°С‚СЊ 5 СЂР°СѓРЅРґРѕРІ",
    "[РќРµРґРµР»СЏ] Р—Р°СЂР°Р·РёС‚СЊ 35 РёРіСЂРѕРєРѕРІ",
    "[РќРµРґРµР»СЏ] РЎРѕРІРµСЂС€РёС‚СЊ 12 РїРѕР±РµРіРѕРІ",
    "[РќРµРґРµР»СЏ] РЎС‹РіСЂР°С‚СЊ 25 СЂР°СѓРЅРґРѕРІ"
};

new const g_iQuestTarget[MAX_QUEST_COUNT] = { 5, 2, 5, 35, 12, 25 };
new const g_iQuestXpReward[MAX_QUEST_COUNT] = { 3, 5, 3, 15, 20, 15 };
new const g_iQuestCoinReward[MAX_QUEST_COUNT] = { 25, 40, 20, 100, 150, 100 };
new const bool:g_bQuestWeekly[MAX_QUEST_COUNT] = { false, false, false, true, true, true };

new g_pData[MAX_PLAYERS + 1][PlayerData];
new bool:g_bLoaded[MAX_PLAYERS + 1];
new bool:g_bIsZombie[MAX_PLAYERS + 1];
new bool:g_bIsMother[MAX_PLAYERS + 1];
new bool:g_bInEscapeZone[MAX_PLAYERS + 1];
new bool:g_bConfirmPrestige[MAX_PLAYERS + 1];
new g_szSteamId[MAX_PLAYERS + 1][36];
new g_iAchProgress[MAX_PLAYERS + 1][MAX_ACH_COUNT];
new g_iAchDone[MAX_PLAYERS + 1][MAX_ACH_COUNT];
new g_iQuestProgress[MAX_PLAYERS + 1][MAX_QUEST_COUNT];
new g_iQuestDone[MAX_PLAYERS + 1][MAX_QUEST_COUNT];
new g_szQuestDayKey[MAX_PLAYERS + 1][16];
new g_szQuestWeekKey[MAX_PLAYERS + 1][16];

// РЈС‡Р°СЃС‚РЅРёРєРё СЂР°СѓРЅРґР° Рё Р°РЅС‚РёС„Р°СЂРј-С‚СЂРµРєРµСЂС‹
new bool:g_bRoundParticipated[33];
new g_iRoundStartTeam[33];
new bool:g_bRoundRewardGiven[33];
new Float:g_flLastInfectReward[33];
new Float:g_flLastKillReward[33];
new Float:g_flLastEscapeReward[33];
new Float:g_flLastQuestReward[33];

new g_iRoundState = RS_WAITING;
new g_iRoundId = 0;
new g_iSessionCounter = 0;
new g_iCountdownLeft = 0;
new bool:g_bMotherPicked = false;
new bool:g_bRoundResultGiven = false;
new bool:g_bEscapeZoneDetected = false;
new g_iAdminTargetId[MAX_PLAYERS + 1];

new g_szNamedTriggers[MAX_NAMED_TRIGS][64];
new g_iNamedTriggerCount = 0;

new Handle:g_hSqlTuple;
new bool:g_bSqlReady = false;
new bool:g_bSqlInitStarted = false;

// РљРІР°СЂС‹ (bioze.cfg)
new g_pEnabled, g_pCountdown, g_pMinPlayers, g_pBotsMother, g_pMotherMult;
new g_pFfHumans, g_pFfZombies, g_pKbEnable, g_pKbScale;
new g_pWaveEnable, g_pWaveInterval, g_pWaveMinHumans, g_pWaveCount;
new g_pClassHp[5], g_pClassSpeed[5];
new g_pRpgEnable, g_pMaxLevel, g_pMaxPrestige;
new g_pXpInfect, g_pXpEscape, g_pXpZKill, g_pXpRoundWin, g_pXpRoundLoss, g_pAllowZKillXp, g_pSaveBots;
new g_pCoinsEnable, g_pCoinsInfect, g_pCoinsEscape, g_pCoinsZKill, g_pCoinsRoundWin;
new g_pVipEnable, g_pVip7Price, g_pVip30Price, g_pVipPermPrice, g_pVipDiscount;
new g_pArmorEnable, g_pArmorPrice, g_pArmorDurability, g_pArmorHitDmg;
new g_pNvgEnable, g_pNvgPrice;
new g_pQuestsEnable, g_pTzOffset;
new g_pEscEnable, g_pEscAutoDetect, g_pEscNamedTrig, g_pEscReqFinal, g_pEscFallback, g_pEscRewardOnce;
new g_pLogEnable, g_pDbName, g_pAutosaveInt;

enum (+= 50) {
    TASK_COUNTDOWN = 5000,
    TASK_WAVE,
    TASK_AUTOSAVE,
    TASK_VIP_CHECK,
    TASK_SQL_WAIT_PLAYER
};

public plugin_init() {
    register_plugin(PLUGIN, VERSION, AUTHOR);

    RegisterCvars();
    AutoExecConfig(true, "bioze");

    // РљРѕРјР°РЅРґС‹ РёРіСЂРѕРєР°
    register_clcmd("chooseteam", "Cmd_MainMenu");
    register_clcmd("say /menu", "Cmd_MainMenu");
    register_clcmd("say /class", "Cmd_ClassMenu");
    register_clcmd("say /shop", "Cmd_ShopMenu");
    register_clcmd("say /inventory", "Cmd_InventoryMenu");
    register_clcmd("say /inv", "Cmd_InventoryMenu");
    register_clcmd("say /me", "Cmd_Profile");
    register_clcmd("say /rank", "Cmd_Profile");
    register_clcmd("say /coins", "Cmd_Coins");
    register_clcmd("say /top", "Cmd_TopMenu");
    register_clcmd("say /prestige", "Cmd_PrestigeMenu");
    register_clcmd("say /vip", "Cmd_VipInfo");
    register_clcmd("say /quests", "Cmd_Quests");
    register_clcmd("say /achievements", "Cmd_Achievements");
    register_clcmd("say /ach", "Cmd_Achievements");
    register_clcmd("say /admin", "Cmd_AdminMenu");
    register_clcmd("say", "Cmd_Say");

    // РђРґРјРёРЅРёСЃС‚СЂР°С‚РёРІРЅС‹Рµ РєРѕРјР°РЅРґС‹
    register_concmd("bioze_give_xp", "Cmd_AdminGiveXp", ADMIN_RCON, "<РЅРёРє/#userid> <РєРѕР»-РІРѕ> [РїСЂРёС‡РёРЅР°]");
    register_concmd("bioze_set_xp", "Cmd_AdminSetXp", ADMIN_RCON, "<РЅРёРє/#userid> <xp>");
    register_concmd("bioze_give_coins", "Cmd_AdminGiveCoins", ADMIN_RCON, "<РЅРёРє/#userid> <РєРѕР»-РІРѕ> [РїСЂРёС‡РёРЅР°]");
    register_concmd("bioze_set_coins", "Cmd_AdminSetCoins", ADMIN_RCON, "<РЅРёРє/#userid> <Р±Р°Р»Р°РЅСЃ>");
    register_concmd("bioze_set_level", "Cmd_AdminSetLevel", ADMIN_RCON, "<РЅРёРє/#userid> <СѓСЂ. 1..50>");
    register_concmd("bioze_set_prestige", "Cmd_AdminSetPrestige", ADMIN_RCON, "<РЅРёРє/#userid> <РїСЂРµСЃС‚РёР¶ 0..10>");
    register_concmd("bioze_give_vip", "Cmd_AdminGiveVip", ADMIN_RCON, "<РЅРёРє/#userid> <7|30|perm>");
    register_concmd("bioze_extend_vip", "Cmd_AdminExtendVip", ADMIN_RCON, "<РЅРёРє/#userid> <РґРЅРµР№>");
    register_concmd("bioze_revoke_vip", "Cmd_AdminRevokeVip", ADMIN_RCON, "<РЅРёРє/#userid>");
    register_concmd("bioze_profile", "Cmd_AdminProfile", ADMIN_BAN, "<РЅРёРє/#userid>");
    register_concmd("bioze_reset_profile", "Cmd_AdminResetProfile", ADMIN_RCON, "<РЅРёРє/#userid>");
    register_concmd("bioze_status", "Cmd_AdminStatus", ADMIN_BAN, "- СЃРѕСЃС‚РѕСЏРЅРёРµ СЃРёСЃС‚РµРјС‹ BioZE");

    // РҐСѓРєРё ReAPI
    RegisterHookChain(RG_CSGameRules_RestartRound, "OnRoundRestart_Post", true);
    RegisterHookChain(RG_CBasePlayer_Spawn, "OnPlayerSpawn_Post", true);
    RegisterHookChain(RG_CBasePlayer_ResetMaxSpeed, "OnResetMaxSpeed_Post", true);
    RegisterHookChain(RG_CBasePlayer_TakeDamage, "OnTakeDamage_Pre", false);
    RegisterHookChain(RG_CBasePlayer_Killed, "OnPlayerKilled_Post", true);
    RegisterHookChain(RG_CBasePlayer_HasRestrictItem, "OnHasRestrictItem_Pre", false);

    // РҐСѓРєРё С‚СЂРёРіРіРµСЂРѕРІ СЌРІР°РєСѓР°С†РёРё
    register_touch("func_escapezone", "player", "OnTouch_EscapeZone");
    register_touch("trigger_multiple", "player", "OnTouch_NamedTrigger");

    LoadMapTriggersConfig();
    DetectEscapeEntities();
    InitSQLite();

    new Float:flSaveInt = floatmax(30.0, get_pcvar_float(g_pAutosaveInt));
    set_task(flSaveInt, "Task_Autosave", TASK_AUTOSAVE, .flags = "b");
    set_task(60.0, "Task_CheckVipExpiry", TASK_VIP_CHECK, .flags = "b");

    LogEvent("РџР»Р°РіРёРЅ %s (%s) РёРЅРёС†РёР°Р»РёР·РёСЂРѕРІР°РЅ.", PLUGIN, VERSION);
}

public plugin_end() {
    remove_task(TASK_COUNTDOWN);
    remove_task(TASK_WAVE);
    remove_task(TASK_AUTOSAVE);
    remove_task(TASK_VIP_CHECK);

    for (new i = 1; i <= MaxClients; i++) {
        remove_task(TASK_SQL_WAIT_PLAYER + i);
        if (is_user_connected(i) && !is_user_hltv(i) && g_bLoaded[i] && g_pData[i][PD_DIRTY]) {
            SavePlayerFull(i);
        }
    }
    if (g_hSqlTuple != Empty_Handle) {
        SQL_FreeHandle(g_hSqlTuple);
    }
}

RegisterCvars() {
    g_pEnabled       = create_cvar("bioze_enabled", "1", FCVAR_NONE, "Р’РєР»СЋС‡РёС‚СЊ РјРѕРґ BioZE", true, 0.0, true, 1.0);
    g_pCountdown     = create_cvar("bioze_countdown", "15", FCVAR_NONE, "РЎРµРєСѓРЅРґ РґРѕ РІС‹Р±РѕСЂР° РќСѓР»РµРІРѕРіРѕ Р·Р°СЂР°Р¶С‘РЅРЅРѕРіРѕ", true, 3.0, true, 120.0);
    g_pMinPlayers    = create_cvar("bioze_min_players_start", "2", FCVAR_NONE, "РњРёРЅ. РёРіСЂРѕРєРѕРІ РґР»СЏ СЃС‚Р°СЂС‚Р° Р·Р°СЂР°Р¶РµРЅРёСЏ", true, 1.0, true, 32.0);
    g_pBotsMother    = create_cvar("bioze_allow_bots_mother", "0", FCVAR_NONE, "Р Р°Р·СЂРµС€РёС‚СЊ Р±РѕС‚Р°Рј СЃС‚Р°РЅРѕРІРёС‚СЊСЃСЏ РќСѓР»РµРІС‹Рј Р·Р°СЂР°Р¶С‘РЅРЅС‹Рј", true, 0.0, true, 1.0);
    g_pMotherMult    = create_cvar("bioze_mother_hp_multiplier", "2.0", FCVAR_NONE, "РњРЅРѕР¶РёС‚РµР»СЊ HP РќСѓР»РµРІРѕРіРѕ Р·Р°СЂР°Р¶С‘РЅРЅРѕРіРѕ", true, 1.0, true, 10.0);

    g_pFfHumans      = create_cvar("bioze_friendly_fire_humans", "0", FCVAR_NONE, "РЈСЂРѕРЅ РјРµР¶РґСѓ Р»СЋРґСЊРјРё", true, 0.0, true, 1.0);
    g_pFfZombies     = create_cvar("bioze_friendly_fire_zombies", "0", FCVAR_NONE, "РЈСЂРѕРЅ РјРµР¶РґСѓ Р·РѕРјР±Рё", true, 0.0, true, 1.0);
    g_pKbEnable      = create_cvar("bioze_zombie_knockback_enable", "1", FCVAR_NONE, "РћС‚Р±СЂР°СЃС‹РІР°РЅРёРµ Р·РѕРјР±Рё", true, 0.0, true, 1.0);
    g_pKbScale       = create_cvar("bioze_zombie_knockback_scale", "0.35", FCVAR_NONE, "РЎРёР»Р° РѕС‚Р±СЂР°СЃС‹РІР°РЅРёСЏ Р·РѕРјР±Рё", true, 0.0, true, 3.0);

    g_pWaveEnable    = create_cvar("bioze_wave_enabled", "1", FCVAR_NONE, "Р’РѕР»РЅС‹ Р·Р°СЂР°Р¶РµРЅРёСЏ", true, 0.0, true, 1.0);
    g_pWaveInterval  = create_cvar("bioze_wave_interval", "45.0", FCVAR_NONE, "РРЅС‚РµСЂРІР°Р» РІРѕР»РЅС‹ (СЃРµРє)", true, 10.0, true, 300.0);
    g_pWaveMinHumans = create_cvar("bioze_min_humans_for_wave", "6", FCVAR_NONE, "РњРёРЅ. Р¶РёРІС‹С… Р»СЋРґРµР№ РґР»СЏ РІРѕР»РЅС‹", true, 2.0, true, 32.0);
    g_pWaveCount     = create_cvar("bioze_wave_infect_count", "1", FCVAR_NONE, "Р—Р°СЂР°Р¶Р°РµРјС‹С… Р·Р° РІРѕР»РЅСѓ", true, 1.0, true, 8.0);

    g_pClassHp[0]    = create_cvar("bioze_zclass_stalker_hp", "1600.0", FCVAR_NONE, "HP РЎС‚Р°Р»РєРµСЂР°", true, 100.0, true, 50000.0);
    g_pClassSpeed[0] = create_cvar("bioze_zclass_stalker_speed", "300.0", FCVAR_NONE, "РЎРєРѕСЂРѕСЃС‚СЊ РЎС‚Р°Р»РєРµСЂР°", true, 150.0, true, 500.0);
    g_pClassHp[1]    = create_cvar("bioze_zclass_tank_hp", "4200.0", FCVAR_NONE, "HP РўР°РЅРєР°", true, 100.0, true, 50000.0);
    g_pClassSpeed[1] = create_cvar("bioze_zclass_tank_speed", "220.0", FCVAR_NONE, "РЎРєРѕСЂРѕСЃС‚СЊ РўР°РЅРєР°", true, 150.0, true, 500.0);
    g_pClassHp[2]    = create_cvar("bioze_zclass_gonome_hp", "2600.0", FCVAR_NONE, "HP Р“РѕРЅРѕРјР°", true, 100.0, true, 50000.0);
    g_pClassSpeed[2] = create_cvar("bioze_zclass_gonome_speed", "255.0", FCVAR_NONE, "РЎРєРѕСЂРѕСЃС‚СЊ Р“РѕРЅРѕРјР°", true, 150.0, true, 500.0);
    g_pClassHp[3]    = create_cvar("bioze_zclass_slum_hp", "3200.0", FCVAR_NONE, "HP РЎР»Р°РјР°", true, 100.0, true, 50000.0);
    g_pClassSpeed[3] = create_cvar("bioze_zclass_slum_speed", "245.0", FCVAR_NONE, "РЎРєРѕСЂРѕСЃС‚СЊ РЎР»Р°РјР°", true, 150.0, true, 500.0);
    g_pClassHp[4]    = create_cvar("bioze_zclass_viphunter_hp", "2900.0", FCVAR_NONE, "HP VIP РћС…РѕС‚РЅРёРєР°", true, 100.0, true, 50000.0);
    g_pClassSpeed[4] = create_cvar("bioze_zclass_viphunter_speed", "275.0", FCVAR_NONE, "РЎРєРѕСЂРѕСЃС‚СЊ VIP РћС…РѕС‚РЅРёРєР°", true, 150.0, true, 500.0);

    g_pRpgEnable     = create_cvar("bioze_rpg_enabled", "1", FCVAR_NONE, "RPG СЃРёСЃС‚РµРјР°", true, 0.0, true, 1.0);
    g_pMaxLevel      = create_cvar("bioze_rpg_max_level", "50", FCVAR_NONE, "РњР°РєСЃ. СѓСЂРѕРІРµРЅСЊ", true, 1.0, true, 50.0);
    g_pMaxPrestige   = create_cvar("bioze_rpg_max_prestige", "10", FCVAR_NONE, "РњР°РєСЃ. РїСЂРµСЃС‚РёР¶", true, 0.0, true, 10.0);

    g_pXpInfect      = create_cvar("bioze_rpg_xp_infect", "1", FCVAR_NONE, "XP Р·Р° Р·Р°СЂР°Р¶РµРЅРёРµ", true, 0.0, true, 5000.0);
    g_pXpEscape      = create_cvar("bioze_rpg_xp_escape", "2", FCVAR_NONE, "XP Р·Р° РїРѕР±РµРі", true, 0.0, true, 5000.0);
    g_pXpZKill       = create_cvar("bioze_rpg_xp_zombie_kill", "1", FCVAR_NONE, "XP Р·Р° СѓР±РёР№СЃС‚РІРѕ Р·РѕРјР±Рё", true, 0.0, true, 5000.0);
    g_pXpRoundWin    = create_cvar("bioze_rpg_xp_round_win", "3", FCVAR_NONE, "XP Р·Р° РїРѕР±РµРґСѓ РєРѕРјР°РЅРґС‹", true, 0.0, true, 5000.0);
    g_pXpRoundLoss   = create_cvar("bioze_rpg_xp_round_loss", "1", FCVAR_NONE, "РЁС‚СЂР°С„ XP Р·Р° РїРѕСЂР°Р¶РµРЅРёРµ РєРѕРјР°РЅРґС‹", true, 0.0, true, 5000.0);
    g_pAllowZKillXp  = create_cvar("bioze_rpg_xp_allow_z_kill", "1", FCVAR_NONE, "Р Р°Р·СЂРµС€РёС‚СЊ XP Р·Р° СѓР±РёР№СЃС‚РІРѕ Р·РѕРјР±Рё", true, 0.0, true, 1.0);
    g_pSaveBots      = create_cvar("bioze_rpg_save_bots", "0", FCVAR_NONE, "РЎРѕС…СЂР°РЅСЏС‚СЊ Р±РѕС‚РѕРІ", true, 0.0, true, 1.0);

    g_pCoinsEnable   = create_cvar("bioze_coins_enabled", "1", FCVAR_NONE, "Р’Р°Р»СЋС‚Р° BioCoins", true, 0.0, true, 1.0);
    g_pCoinsInfect   = create_cvar("bioze_coins_infection", "2", FCVAR_NONE, "BioCoins Р·Р° Р·Р°СЂР°Р¶РµРЅРёРµ", true, 0.0, true, 1000.0);
    g_pCoinsEscape   = create_cvar("bioze_coins_escape", "5", FCVAR_NONE, "BioCoins Р·Р° РїРѕР±РµРі", true, 0.0, true, 1000.0);
    g_pCoinsZKill    = create_cvar("bioze_coins_zombie_kill", "2", FCVAR_NONE, "BioCoins Р·Р° СѓР±РёР№СЃС‚РІРѕ Р·РѕРјР±Рё", true, 0.0, true, 1000.0);
    g_pCoinsRoundWin = create_cvar("bioze_coins_round_win", "5", FCVAR_NONE, "BioCoins Р·Р° РїРѕР±РµРґСѓ РєРѕРјР°РЅРґС‹", true, 0.0, true, 1000.0);

    g_pVipEnable     = create_cvar("bioze_vip_enabled", "1", FCVAR_NONE, "VIP СЃРёСЃС‚РµРјР°", true, 0.0, true, 1.0);
    g_pVip7Price     = create_cvar("bioze_vip_7days_price", "150", FCVAR_NONE, "Р¦РµРЅР° VIP 7 РґРЅРµР№", true, 1.0, true, 1000000.0);
    g_pVip30Price    = create_cvar("bioze_vip_30days_price", "450", FCVAR_NONE, "Р¦РµРЅР° VIP 30 РґРЅРµР№", true, 1.0, true, 1000000.0);
    g_pVipPermPrice  = create_cvar("bioze_vip_permanent_price", "1500", FCVAR_NONE, "Р¦РµРЅР° VIP РЅР°РІСЃРµРіРґР°", true, 1.0, true, 1000000.0);
    g_pVipDiscount   = create_cvar("bioze_vip_discount_pct", "15", FCVAR_NONE, "РЎРєРёРґРєР° VIP РІ РјР°РіР°Р·РёРЅРµ (%)", true, 0.0, true, 50.0);

    g_pArmorEnable     = create_cvar("bioze_armor_enabled", "1", FCVAR_NONE, "Р—Р°С‰РёС‚Р° РѕС‚ Р·Р°СЂР°Р¶РµРЅРёСЏ", true, 0.0, true, 1.0);
    g_pArmorPrice      = create_cvar("bioze_armor_price", "10", FCVAR_NONE, "Р¦РµРЅР° Р·Р°С‰РёС‚С‹", true, 1.0, true, 100000.0);
    g_pArmorDurability = create_cvar("bioze_armor_durability", "100", FCVAR_NONE, "РџСЂРѕС‡РЅРѕСЃС‚СЊ Р·Р°С‰РёС‚С‹", true, 10.0, true, 10000.0);
    g_pArmorHitDmg     = create_cvar("bioze_armor_damage_per_hit", "35", FCVAR_NONE, "РџРѕС‚РµСЂСЏ РїСЂРѕС‡РЅРѕСЃС‚Рё Р·Р° СѓРґР°СЂ", true, 1.0, true, 10000.0);

    g_pNvgEnable     = create_cvar("bioze_nvg_enabled", "1", FCVAR_NONE, "РќРѕС‡РЅРѕРµ РІРёРґРµРЅРёРµ", true, 0.0, true, 1.0);
    g_pNvgPrice      = create_cvar("bioze_nvg_price", "15", FCVAR_NONE, "Р¦РµРЅР° РџРќР’", true, 1.0, true, 100000.0);

    g_pQuestsEnable  = create_cvar("bioze_quests_enabled", "1", FCVAR_NONE, "Р—Р°РґР°РЅРёСЏ", true, 0.0, true, 1.0);
    g_pTzOffset      = create_cvar("bioze_quests_tz_offset", "3", FCVAR_NONE, "РЎРјРµС‰РµРЅРёРµ С‡Р°СЃРѕРІРѕРіРѕ РїРѕСЏСЃР° (С‡)", true, -12.0, true, 14.0);

    g_pEscEnable     = create_cvar("bioze_escape_enabled", "1", FCVAR_NONE, "РЎРёСЃС‚РµРјР° СЌРІР°РєСѓР°С†РёРё", true, 0.0, true, 1.0);
    g_pEscAutoDetect = create_cvar("bioze_escape_auto_detect", "1", FCVAR_NONE, "РђРІС‚РѕРѕРїСЂРµРґРµР»РµРЅРёРµ Р·РѕРЅ СЌРІР°РєСѓР°С†РёРё", true, 0.0, true, 1.0);
    g_pEscNamedTrig  = create_cvar("bioze_escape_named_triggers", "1", FCVAR_NONE, "РСЃРїРѕР»СЊР·РѕРІР°С‚СЊ РёРјРµРЅРѕРІР°РЅРЅС‹Рµ С‚СЂРёРіРіРµСЂС‹ РєР°СЂС‚С‹", true, 0.0, true, 1.0);
    g_pEscReqFinal   = create_cvar("bioze_escape_require_final_zone", "0", FCVAR_NONE, "РўСЂРµР±РѕРІР°С‚СЊ РЅР°С…РѕР¶РґРµРЅРёРµ РІ Р·РѕРЅРµ РґР»СЏ РїРѕР±РµРґС‹", true, 0.0, true, 1.0);
    g_pEscFallback   = create_cvar("bioze_escape_round_fallback", "1", FCVAR_NONE, "РџРѕР±РµРґР° Р»СЋРґРµР№ РїСЂРё РіРёР±РµР»Рё РІСЃРµС… Р·РѕРјР±Рё", true, 0.0, true, 1.0);
    g_pEscRewardOnce = create_cvar("bioze_escape_reward_once", "1", FCVAR_NONE, "РќР°РіСЂР°РґР° Р·Р° РїРѕР±РµРі РѕРґРёРЅ СЂР°Р· Р·Р° СЂР°СѓРЅРґ", true, 0.0, true, 1.0);

    g_pLogEnable     = create_cvar("bioze_log_enabled", "1", FCVAR_NONE, "Р›РѕРіРёСЂРѕРІР°РЅРёРµ", true, 0.0, true, 1.0);
    g_pDbName        = create_cvar("bioze_sqlite_db_name", "bioze_rpg.sq3", FCVAR_NONE, "РРјСЏ С„Р°Р№Р»Р° Р‘Р” SQLite");
    g_pAutosaveInt   = create_cvar("bioze_autosave_interval", "120.0", FCVAR_NONE, "РРЅС‚РµСЂРІР°Р» Р°РІС‚РѕСЃРѕС…СЂР°РЅРµРЅРёСЏ (СЃРµРє)", true, 30.0, true, 1800.0);
}

bool:IsPlayerExcluded(const id) {
    if (id < 1 || id > MaxClients) return true;
    if (is_user_hltv(id)) return true;
    if (is_user_bot(id) && get_pcvar_num(g_pSaveBots) <= 0) return true;
    return false;
}

MarkDirty(const id) {
    if (id >= 1 && id <= MaxClients && !IsPlayerExcluded(id)) {
        g_pData[id][PD_DIRTY] = 1;
    }
}

LogEvent(const szFmt[], any:...) {
    if (get_pcvar_num(g_pLogEnable) <= 0) return;

    new szMsg[256];
    vformat(szMsg, charsmax(szMsg), szFmt, 2);
    log_to_file("bioze_core.log", "[BioZE] %s", szMsg);
}

// ================= РР’РђРљРЈРђР¦РРЇ Р РљРђР РўР« =================
LoadMapTriggersConfig() {
    g_iNamedTriggerCount = 0;

    new szMap[64], szCfgDir[128], szFilePath[192];
    get_mapname(szMap, charsmax(szMap));
    strtolower(szMap);
    get_configsdir(szCfgDir, charsmax(szCfgDir));

    formatex(szFilePath, charsmax(szFilePath), "%s/bioze_maps.ini", szCfgDir);
    if (!file_exists(szFilePath)) return;

    new iFile = fopen(szFilePath, "rt");
    if (!iFile) return;

    new szLine[160], szFileMap[64], szTrigName[64];
    while (!feof(iFile) && g_iNamedTriggerCount < MAX_NAMED_TRIGS) {
        fgets(iFile, szLine, charsmax(szLine));
        trim(szLine);
        if (!szLine[0] || szLine[0] == ';' || szLine[0] == '#') continue;

        parse(szLine, szFileMap, charsmax(szFileMap), szTrigName, charsmax(szTrigName));
        strtolower(szFileMap);

        if (equal(szFileMap, szMap) && szTrigName[0]) {
            copy(g_szNamedTriggers[g_iNamedTriggerCount], charsmax(g_szNamedTriggers[]), szTrigName);
            g_iNamedTriggerCount++;
        }
    }
    fclose(iFile);
    LogEvent("РљР°СЂС‚Р° %s: Р·Р°РіСЂСѓР¶РµРЅРѕ %d РёРјРµРЅРѕРІР°РЅРЅС‹С… С‚СЂРёРіРіРµСЂРѕРІ СЌРІР°РєСѓР°С†РёРё.", szMap, g_iNamedTriggerCount);
}

DetectEscapeEntities() {
    g_bEscapeZoneDetected = false;
    if (get_pcvar_num(g_pEscAutoDetect) > 0 && rg_find_ent_by_class(-1, "func_escapezone") > 0) {
        g_bEscapeZoneDetected = true;
    }
    if (get_pcvar_num(g_pEscNamedTrig) > 0 && g_iNamedTriggerCount > 0) {
        g_bEscapeZoneDetected = true;
    }
}

public OnTouch_EscapeZone(const iEnt, const iToucher) {
    if (!is_user_alive(iToucher) || is_user_hltv(iToucher) || g_bIsZombie[iToucher]) return;
    if (g_iRoundState != RS_ACTIVE || get_pcvar_num(g_pEscEnable) <= 0) return;

    g_bInEscapeZone[iToucher] = true;
    if (get_pcvar_num(g_pEscReqFinal) <= 0) {
        GrantEscapeToPlayer(iToucher);
    }
}

public OnTouch_NamedTrigger(const iEnt, const iToucher) {
    if (get_pcvar_num(g_pEscNamedTrig) <= 0 || g_iNamedTriggerCount <= 0) return;
    if (!is_user_alive(iToucher) || is_user_hltv(iToucher) || g_bIsZombie[iToucher]) return;
    if (g_iRoundState != RS_ACTIVE || get_pcvar_num(g_pEscEnable) <= 0) return;

    new szTargetName[64];
    get_entvar(iEnt, var_targetname, szTargetName, charsmax(szTargetName));
    if (!szTargetName[0]) return;

    for (new i = 0; i < g_iNamedTriggerCount; i++) {
        if (equal(szTargetName, g_szNamedTriggers[i])) {
            g_bInEscapeZone[iToucher] = true;
            if (get_pcvar_num(g_pEscReqFinal) <= 0) {
                GrantEscapeToPlayer(iToucher);
            }
            break;
        }
    }
}

GrantEscapeToPlayer(const id) {
    if (!is_user_connected(id) || is_user_hltv(id) || g_bIsZombie[id]) return;
    if (get_pcvar_num(g_pEscRewardOnce) > 0 && g_pData[id][PD_ROUND_ESCAPED]) return;
    if (!CanReceiveActionReward(id, g_flLastEscapeReward[id], ESCAPE_CD)) return;

    g_flLastEscapeReward[id] = get_gametime();
    g_pData[id][PD_ROUND_ESCAPED] = true;
    g_pData[id][PD_ESCAPES]++;
    MarkDirty(id);

    new iXp = get_pcvar_num(g_pXpEscape);
    new iCoins = get_pcvar_num(g_pCoinsEscape);

    AwardXp(id, iXp, "СѓСЃРїРµС€РЅС‹Р№ РїРѕР±РµРі", true);
    AwardCoins(id, iCoins, "escape", "РїРѕР±РµРі РёР· Р·РѕРЅС‹ Р·Р°СЂР°Р¶РµРЅРёСЏ", "system");
    AdvanceQuest(id, Q_DAILY_ESCAPE, 1);
    AdvanceQuest(id, Q_WEEKLY_ESCAPE, 1);
    CheckAchievements(id);

    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈСЃРїРµС€РЅР°СЏ СЌРІР°РєСѓР°С†РёСЏ! РќР°РіСЂР°РґР°: ^4+%d XP ^1Рё ^4+%d BioCoins^1.", iXp, iCoins);
}

AwardRoundResult(const bool:bHumansWon) {
    if (g_bRoundResultGiven) return;
    g_bRoundResultGiven = true;

    new iWinXp = get_pcvar_num(g_pXpRoundWin);
    new iLossXp = get_pcvar_num(g_pXpRoundLoss);
    new iWinCoins = get_pcvar_num(g_pCoinsRoundWin);

    for (new i = 1; i <= MaxClients; i++) {
        if (!is_user_connected(i) || is_user_hltv(i)) continue;
        if (!g_bRoundParticipated[i] || g_bRoundRewardGiven[i]) continue;
        if (IsPlayerExcluded(i)) continue;

        g_bRoundRewardGiven[i] = true;

        new bool:bIsHumanSide;
        if (g_bIsZombie[i]) {
            bIsHumanSide = false;
        } else if (g_iRoundStartTeam[i] == 1) {
            bIsHumanSide = false;
        } else {
            bIsHumanSide = true;
        }

        if (bHumansWon) {
            if (bIsHumanSide) {
                AwardXp(i, iWinXp, "РїРѕР±РµРґР° Р»СЋРґРµР№", true);
                AwardCoins(i, iWinCoins, "round_win", "РїРѕР±РµРґР° Р»СЋРґРµР№ РІ СЂР°СѓРЅРґРµ", "system");
            } else {
                PenaltyXp(i, iLossXp, "РїРѕСЂР°Р¶РµРЅРёРµ Р·РѕРјР±Рё РІ СЂР°СѓРЅРґРµ");
            }
        } else {
            if (!bIsHumanSide) {
                AwardXp(i, iWinXp, "РїРѕР±РµРґР° Р·РѕРјР±Рё", true);
                AwardCoins(i, iWinCoins, "round_win", "РїРѕР±РµРґР° Р·РѕРјР±Рё РІ СЂР°СѓРЅРґРµ", "system");
            } else {
                PenaltyXp(i, iLossXp, "РїРѕСЂР°Р¶РµРЅРёРµ Р»СЋРґРµР№ РІ СЂР°СѓРЅРґРµ");
            }
        }
        MarkDirty(i);
    }
}

FinishHumansVictory() {
    if (g_iRoundState == RS_ENDED) return;
    g_iRoundState = RS_ENDED;

    remove_task(TASK_COUNTDOWN);
    remove_task(TASK_WAVE);

    new bool:bReqZone = bool:(get_pcvar_num(g_pEscReqFinal) > 0);
    for (new i = 1; i <= MaxClients; i++) {
        if (!is_user_alive(i) || is_user_hltv(i) || g_bIsZombie[i]) continue;
        if (!bReqZone || g_bInEscapeZone[i]) {
            GrantEscapeToPlayer(i);
        }
    }

    AwardRoundResult(true);

    client_print_color(
        0,
        print_team_default,
        "^4[РЎРµСЂРІРµСЂ] ^1Р’С‹Р¶РёРІС€РёРµ СѓСЃРїРµС€РЅРѕ СЌРІР°РєСѓРёСЂРѕРІР°Р»РёСЃСЊ."
    );

    rg_round_end(5.0, WINSTATUS_CTS, ROUND_CTS_WIN, "Р’С‹Р¶РёРІС€РёРµ СѓСЃРїРµС€РЅРѕ СЌРІР°РєСѓРёСЂРѕРІР°Р»РёСЃСЊ.");
}

FinishZombiesVictory() {
    if (g_iRoundState == RS_ENDED) return;
    g_iRoundState = RS_ENDED;

    remove_task(TASK_COUNTDOWN);
    remove_task(TASK_WAVE);

    AwardRoundResult(false);

    client_print_color(
        0,
        print_team_default,
        "^4[РЎРµСЂРІРµСЂ] ^1Р’РёСЂСѓСЃ РїРѕР»РЅРѕСЃС‚СЊСЋ СЂР°СЃРїСЂРѕСЃС‚СЂР°РЅРёР»СЃСЏ."
    );

    rg_round_end(5.0, WINSTATUS_TERRORISTS, ROUND_TERRORISTS_WIN, "Р’РёСЂСѓСЃ РїРѕР»РЅРѕСЃС‚СЊСЋ СЂР°СЃРїСЂРѕСЃС‚СЂР°РЅРёР»СЃСЏ.");
}

// ================= Р РђРЈРќР”, РќРЈР›Р•Р’РћР™ Р—РђР РђР–РЃРќРќР«Р™, Р’РћР›РќР« Р Р—РђР РђР–Р•РќРР• =================
public client_putinserver(const id) {
    ResetPlayerSlot(id);
    if (is_user_hltv(id)) return;
    if (is_user_bot(id) && get_pcvar_num(g_pSaveBots) <= 0) return;

    get_user_authid(id, g_szSteamId[id], charsmax(g_szSteamId[]));
    g_pData[id][PD_SESSION_ID] = ++g_iSessionCounter;

    if (g_bSqlReady) {
        LoadPlayerFromDb(id);
    } else {
        new iArgs[2];
        iArgs[0] = id;
        iArgs[1] = g_pData[id][PD_SESSION_ID];
        set_task(0.5, "Task_WaitSqlAndLoad", TASK_SQL_WAIT_PLAYER + id, iArgs, sizeof(iArgs), "b");
    }
}

public Task_WaitSqlAndLoad(const iArgs[]) {
    new id = iArgs[0];
    if (!is_user_connected(id) || is_user_hltv(id) || g_pData[id][PD_SESSION_ID] != iArgs[1]) {
        remove_task(TASK_SQL_WAIT_PLAYER + id);
        return;
    }

    if (g_bSqlReady) {
        remove_task(TASK_SQL_WAIT_PLAYER + id);
        LoadPlayerFromDb(id);
    }
}

public client_disconnected(const id) {
    remove_task(TASK_SQL_WAIT_PLAYER + id);
    if (!is_user_hltv(id) && g_bLoaded[id] && g_pData[id][PD_DIRTY]) {
        SavePlayerFull(id);
    }
    ResetPlayerSlot(id);
    CheckRoundConditions();
}

ResetPlayerSlot(const id) {
    for (new i = 0; i < PlayerData; i++) {
        g_pData[id][i] = 0;
    }
    g_pData[id][PD_LEVEL] = 1;
    g_pData[id][PD_ZCLASS] = ZCLASS_GONOME;
    g_bLoaded[id] = false;
    g_bIsZombie[id] = false;
    g_bIsMother[id] = false;
    g_bInEscapeZone[id] = false;
    g_bConfirmPrestige[id] = false;
    g_bRoundParticipated[id] = false;
    g_iRoundStartTeam[id] = 0;
    g_bRoundRewardGiven[id] = false;
    g_flLastInfectReward[id] = 0.0;
    g_flLastKillReward[id] = 0.0;
    g_flLastEscapeReward[id] = 0.0;
    g_flLastQuestReward[id] = 0.0;
    g_szSteamId[id][0] = '^0';

    for (new a = 0; a < MAX_ACH_COUNT; a++) {
        g_iAchProgress[id][a] = 0;
        g_iAchDone[id][a] = 0;
    }
    for (new q = 0; q < MAX_QUEST_COUNT; q++) {
        g_iQuestProgress[id][q] = 0;
        g_iQuestDone[id][q] = 0;
    }
}

public OnRoundRestart_Post() {
    if (get_pcvar_num(g_pEnabled) <= 0) return;

    g_iRoundId++;
    g_iRoundState = RS_COUNTDOWN;
    g_bMotherPicked = false;
    g_bRoundResultGiven = false;

    remove_task(TASK_COUNTDOWN);
    remove_task(TASK_WAVE);

    for (new i = 1; i <= MaxClients; i++) {
        g_bIsZombie[i] = false;
        g_bIsMother[i] = false;
        g_bInEscapeZone[i] = false;
        g_bConfirmPrestige[i] = false;
        g_bRoundParticipated[i] = false;
        g_iRoundStartTeam[i] = 0;
        g_bRoundRewardGiven[i] = false;
        g_pData[i][PD_ROUND_INF] = 0;
        g_pData[i][PD_ROUND_ESCAPED] = false;
        g_pData[i][PD_ROUND_PLAYED] = false;

        if (!is_user_connected(i) || is_user_hltv(i)) continue;

        new CsTeams:team = cs_get_user_team(i);
        if (is_user_alive(i) || team == CS_TEAM_CT || team == CS_TEAM_T) {
            g_bRoundParticipated[i] = true;
            g_iRoundStartTeam[i] = (team == CS_TEAM_T) ? 1 : 2;
        }

        if (is_user_alive(i) && !IsPlayerExcluded(i)) {
            g_pData[i][PD_ROUNDS]++;
            g_pData[i][PD_ROUND_PLAYED] = true;
            MarkDirty(i);
            AdvanceQuest(i, Q_DAILY_ROUNDS, 1);
            AdvanceQuest(i, Q_WEEKLY_ROUNDS, 1);
            CheckAchievements(i);
        }
    }

    g_iCountdownLeft = get_pcvar_num(g_pCountdown);
    new iArgs[2];
    iArgs[0] = g_iRoundId;
    set_task(1.0, "Task_Countdown", TASK_COUNTDOWN, iArgs, sizeof(iArgs), "b");
}

public Task_Countdown(const iArgs[]) {
    if (iArgs[0] != g_iRoundId || g_iRoundState != RS_COUNTDOWN) {
        remove_task(TASK_COUNTDOWN);
        return;
    }

    if (g_iCountdownLeft > 0) {
        client_print(0, print_center, "Р Р°СЃРїСЂРѕСЃС‚СЂР°РЅРµРЅРёРµ РІРёСЂСѓСЃР° С‡РµСЂРµР·: %d СЃРµРє.", g_iCountdownLeft);
        g_iCountdownLeft--;
        return;
    }

    remove_task(TASK_COUNTDOWN);
    PickMotherZombie();
}

PickMotherZombie() {
    if (g_iRoundState != RS_COUNTDOWN || g_bMotherPicked) return;

    new iCandidates[MAX_PLAYERS], iCount = 0;
    new bool:bAllowBots = bool:(get_pcvar_num(g_pBotsMother) > 0);

    for (new i = 1; i <= MaxClients; i++) {
        if (!is_user_alive(i) || is_user_hltv(i) || g_bIsZombie[i]) continue;
        if (!bAllowBots && is_user_bot(i)) continue;
        iCandidates[iCount++] = i;
    }

    if (iCount < get_pcvar_num(g_pMinPlayers)) {
        g_iRoundState = RS_WAITING;
        client_print_color(0, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РќРµРґРѕСЃС‚Р°С‚РѕС‡РЅРѕ РёРіСЂРѕРєРѕРІ РґР»СЏ СЃС‚Р°СЂС‚Р° Р·Р°СЂР°Р¶РµРЅРёСЏ.");
        return;
    }

    g_bMotherPicked = true;
    g_iRoundState = RS_ACTIVE;

    client_print_color(
        0,
        print_team_default,
        "^4[РЎРµСЂРІРµСЂ] ^1РќР°С‡Р°Р»РѕСЃСЊ СЂР°СЃРїСЂРѕСЃС‚СЂР°РЅРµРЅРёРµ РІРёСЂСѓСЃР°!"
    );

    new iMother = iCandidates[random(iCount)];
    g_bRoundParticipated[iMother] = true;
    TurnIntoZombie(iMother, true);

    new Float:flMult = get_pcvar_float(g_pMotherMult);
    new Float:flHp = Float:get_entvar(iMother, var_health) * flMult;
    set_entvar(iMother, var_health, flHp);
    set_entvar(iMother, var_max_health, flHp);

    client_print_color(
        0,
        print_team_default,
        "^4[РЎРµСЂРІРµСЂ] ^3%n ^1СЃС‚Р°Р» ^4РќСѓР»РµРІС‹Рј Р·Р°СЂР°Р¶С‘РЅРЅС‹Рј^1.",
        iMother
    );

    if (get_pcvar_num(g_pWaveEnable) > 0) {
        new iWaveArgs[1];
        iWaveArgs[0] = g_iRoundId;
        set_task(get_pcvar_float(g_pWaveInterval), "Task_Wave", TASK_WAVE, iWaveArgs, sizeof(iWaveArgs), "b");
    }
}

public Task_Wave(const iArgs[]) {
    if (iArgs[0] != g_iRoundId || g_iRoundState != RS_ACTIVE) {
        remove_task(TASK_WAVE);
        return;
    }

    new iHumans[MAX_PLAYERS], iHumanCount = 0;
    for (new i = 1; i <= MaxClients; i++) {
        if (is_user_alive(i) && !is_user_hltv(i) && !g_bIsZombie[i]) {
            iHumans[iHumanCount++] = i;
        }
    }

    if (iHumanCount < get_pcvar_num(g_pWaveMinHumans)) return;

    new iToInfect = min(get_pcvar_num(g_pWaveCount), iHumanCount - 1);
    for (new n = 0; n < iToInfect && iHumanCount > 1; n++) {
        new iPick = random(iHumanCount);
        new iTarget = iHumans[iPick];
        if (!g_bIsMother[iTarget] && is_user_alive(iTarget) && !g_bIsZombie[iTarget]) {
            TurnIntoZombie(iTarget, false);
            client_print_color(
                0,
                print_team_default,
                "^4[РЎРµСЂРІРµСЂ] ^3%n ^1Р±С‹Р» Р·Р°СЂР°Р¶С‘РЅ.",
                iTarget
            );
        }
        iHumans[iPick] = iHumans[--iHumanCount];
    }
}

TurnIntoZombie(const id, const bool:bMother) {
    if (!is_user_alive(id) || is_user_hltv(id)) return;
    if (!bMother && g_bIsZombie[id]) return;

    g_bIsZombie[id] = true;
    g_bIsMother[id] = bMother;
    g_bInEscapeZone[id] = false;
    g_bRoundParticipated[id] = true;

    rg_set_user_team(id, TEAM_TERRORIST, MODEL_UNASSIGNED);
    rg_remove_all_items(id);
    rg_give_item(id, "weapon_knife");

    ApplyZombieClassStats(id);
    CheckRoundConditions();
}

ApplyZombieClassStats(const id) {
    new iClass = g_pData[id][PD_ZCLASS];
    if (iClass < 0 || iClass >= ZombieClassId) iClass = ZCLASS_GONOME;
    if (g_bZClassVipOnly[iClass] && !IsPlayerVip(id)) {
        iClass = ZCLASS_GONOME;
        g_pData[id][PD_ZCLASS] = iClass;
    }

    new Float:flHp = get_pcvar_float(g_pClassHp[iClass]);
    new Float:flSpeed = get_pcvar_float(g_pClassSpeed[iClass]);

    set_entvar(id, var_health, flHp);
    set_entvar(id, var_max_health, flHp);
    set_entvar(id, var_armorvalue, 0.0);
    set_entvar(id, var_maxspeed, flSpeed);
}

public OnPlayerSpawn_Post(const id) {
    if (!is_user_alive(id) || is_user_hltv(id)) return;

    if (g_iRoundState != RS_ACTIVE) {
        g_bIsZombie[id] = false;
        g_bIsMother[id] = false;
        g_bRoundParticipated[id] = true;
        if (g_iRoundStartTeam[id] == 0) {
            g_iRoundStartTeam[id] = (cs_get_user_team(id) == CS_TEAM_T) ? 1 : 2;
        }
        rg_set_user_team(id, TEAM_CT, MODEL_UNASSIGNED);
        ApplyNvgVisual(id);
    } else if (g_bIsZombie[id]) {
        TurnIntoZombie(id, g_bIsMother[id]);
    }
}

public OnResetMaxSpeed_Post(const id) {
    if (!is_user_alive(id) || is_user_hltv(id) || !g_bIsZombie[id]) return;

    new iClass = clamp(g_pData[id][PD_ZCLASS], 0, ZombieClassId - 1);
    new Float:flSpeed = get_pcvar_float(g_pClassSpeed[iClass]);
    set_entvar(id, var_maxspeed, flSpeed);
}

public OnHasRestrictItem_Pre(const id, const ItemID:iItem, const ItemRestType:iType) {
    if (g_bIsZombie[id] && iItem != ITEM_KNIFE) {
        SetHookChainReturn(ATYPE_INTEGER, true);
        return HC_SUPERCEDE;
    }
    return HC_CONTINUE;
}

public OnTakeDamage_Pre(const iVictim, const iInflictor, const iAttacker, Float:flDamage, const iBitsDamageType) {
    if (!is_user_alive(iVictim) || is_user_hltv(iVictim)) return HC_CONTINUE;

    new bool:bValidAttacker = bool:(iAttacker >= 1 && iAttacker <= MaxClients && is_user_alive(iAttacker) && !is_user_hltv(iAttacker));
    if (!bValidAttacker) return HC_CONTINUE;

    // Р”СЂСѓР¶РµСЃС‚РІРµРЅРЅС‹Р№ РѕРіРѕРЅСЊ
    if (g_bIsZombie[iAttacker] && g_bIsZombie[iVictim]) {
        if (get_pcvar_num(g_pFfZombies) <= 0) {
            SetHookChainArg(4, ATYPE_FLOAT, 0.0);
            return HC_SUPERCEDE;
        }
        return HC_CONTINUE;
    }

    if (!g_bIsZombie[iAttacker] && !g_bIsZombie[iVictim] && iAttacker != iVictim) {
        if (get_pcvar_num(g_pFfHumans) <= 0) {
            SetHookChainArg(4, ATYPE_FLOAT, 0.0);
            return HC_SUPERCEDE;
        }
        return HC_CONTINUE;
    }

    // РђС‚Р°РєР° Р·РѕРјР±Рё РїРѕ С‡РµР»РѕРІРµРєСѓ
    if (g_bIsZombie[iAttacker] && !g_bIsZombie[iVictim]) {
        if (g_iRoundState != RS_ACTIVE) {
            SetHookChainArg(4, ATYPE_FLOAT, 0.0);
            return HC_SUPERCEDE;
        }

        // РџСЂРѕРІРµСЂРєР° Р·Р°С‰РёС‚С‹ РѕС‚ Р·Р°СЂР°Р¶РµРЅРёСЏ
        if (get_pcvar_num(g_pArmorEnable) > 0 && g_pData[iVictim][PD_ARMOR_HP] > 0) {
            new iHitLoss = get_pcvar_num(g_pArmorHitDmg);
            g_pData[iVictim][PD_ARMOR_HP] -= iHitLoss;
            if (g_pData[iVictim][PD_ARMOR_HP] < 0) g_pData[iVictim][PD_ARMOR_HP] = 0;
            MarkDirty(iVictim);

            client_print_color(iVictim, print_team_default,
                "^4[РЎРµСЂРІРµСЂ] ^1Р—Р°С‰РёС‚Р° РѕС‚СЂР°Р·РёР»Р° Р·Р°СЂР°Р¶РµРЅРёРµ! РћСЃС‚Р°С‚РѕРє РїСЂРѕС‡РЅРѕСЃС‚Рё: ^4%d^1.", g_pData[iVictim][PD_ARMOR_HP]);

            SetHookChainArg(4, ATYPE_FLOAT, 15.0);
            return HC_CONTINUE;
        }

        TurnIntoZombie(iVictim, false);
        SetHookChainArg(4, ATYPE_FLOAT, 0.0);

        client_print_color(
            0,
            print_team_default,
            "^4[РЎРµСЂРІРµСЂ] ^3%n ^1Р±С‹Р» Р·Р°СЂР°Р¶С‘РЅ.",
            iVictim
        );

        if (CanReceiveActionReward(iAttacker, g_flLastInfectReward[iAttacker], INFECT_CD)) {
            g_flLastInfectReward[iAttacker] = get_gametime();
            g_pData[iAttacker][PD_INFECTIONS]++;
            g_pData[iAttacker][PD_ROUND_INF]++;
            MarkDirty(iAttacker);
            AwardXp(iAttacker, get_pcvar_num(g_pXpInfect), "Р·Р°СЂР°Р¶РµРЅРёРµ", true);
            AwardCoins(iAttacker, get_pcvar_num(g_pCoinsInfect), "infect", "Р·Р°СЂР°Р¶РµРЅРёРµ РёРіСЂРѕРєР°", "system");
            AdvanceQuest(iAttacker, Q_DAILY_INFECT, 1);
            AdvanceQuest(iAttacker, Q_WEEKLY_INFECT, 1);
            CheckAchievements(iAttacker);
        }
        return HC_SUPERCEDE;
    }

    // Р§РµР»РѕРІРµРє Р°С‚Р°РєСѓРµС‚ Р·РѕРјР±Рё: Р°РєРєСѓСЂР°С‚РЅС‹Р№ knockback Р±РµР· Р±Р»РѕРєРёСЂРѕРІРєРё РїСЂС‹Р¶РєР°
    if (!g_bIsZombie[iAttacker] && g_bIsZombie[iVictim] && get_pcvar_num(g_pKbEnable) > 0) {
        new Float:flScale = get_pcvar_float(g_pKbScale) * (flDamage / 25.0);
        if (flScale > 0.0) {
            new Float:flAttOrigin[3], Float:flVicOrigin[3], Float:flDir[3], Float:flVel[3];
            get_entvar(iAttacker, var_origin, flAttOrigin);
            get_entvar(iVictim, var_origin, flVicOrigin);
            get_entvar(iVictim, var_velocity, flVel);

            flDir[0] = flVicOrigin[0] - flAttOrigin[0];
            flDir[1] = flVicOrigin[1] - flAttOrigin[1];
            flDir[2] = 0.0;

            new Float:flLen = floatsqroot(flDir[0] * flDir[0] + flDir[1] * flDir[1]);
            if (flLen > 1.0) {
                flVel[0] += (flDir[0] / flLen) * (flScale * 180.0);
                flVel[1] += (flDir[1] / flLen) * (flScale * 180.0);
                set_entvar(iVictim, var_velocity, flVel);
            }
        }
    }

    return HC_CONTINUE;
}

public OnPlayerKilled_Post(const iVictim, const iKiller, const iInflictor) {
    if (iKiller >= 1 && iKiller <= MaxClients && iKiller != iVictim && is_user_connected(iKiller) && !is_user_hltv(iKiller)) {
        if (g_bIsZombie[iVictim] && !g_bIsZombie[iKiller] && get_pcvar_num(g_pAllowZKillXp) > 0) {
            if (CanReceiveActionReward(iKiller, g_flLastKillReward[iKiller], KILL_CD)) {
                g_flLastKillReward[iKiller] = get_gametime();
                g_pData[iKiller][PD_KILLS]++;
                MarkDirty(iKiller);
                AwardXp(iKiller, get_pcvar_num(g_pXpZKill), "СѓР±РёР№СЃС‚РІРѕ Р·РѕРјР±Рё", true);
                AwardCoins(iKiller, get_pcvar_num(g_pCoinsZKill), "zkill", "СѓР±РёР№СЃС‚РІРѕ Р·РѕРјР±Рё", "system");
                CheckAchievements(iKiller);
            }
        }
    }
    CheckRoundConditions();
}

CheckRoundConditions() {
    if (g_iRoundState != RS_ACTIVE) return;

    new iHumans = 0, iZombies = 0;
    for (new i = 1; i <= MaxClients; i++) {
        if (!is_user_alive(i) || is_user_hltv(i)) continue;
        if (g_bIsZombie[i]) iZombies++;
        else iHumans++;
    }

    if (iHumans == 0) {
        FinishZombiesVictory();
    } else if (iZombies == 0 && get_pcvar_num(g_pEscFallback) > 0) {
        FinishHumansVictory();
    }
}

// ================= РђРќРўРР¤РђР Рњ, RPG, РџР Р•РЎРўРР– Р РРљРћРќРћРњРРљРђ =================
bool:CanReceiveActionReward(const id, const Float:flLastTime, const Float:flCd) {
    if (!is_user_connected(id) || IsPlayerExcluded(id)) return false;
    if (g_iRoundState != RS_ACTIVE) return false;

    new Float:flNow = get_gametime();
    if (flNow - flLastTime < flCd) return false;

    return true;
}

GetXpRequiredForLevel(const iLevel) {
    new iLvl = max(1, iLevel);
    return 200 + (iLvl * 75) + (iLvl * iLvl * 5);
}

RecalculateLevel(const id) {
    if (get_pcvar_num(g_pRpgEnable) <= 0) return;

    new iMaxLvl = clamp(get_pcvar_num(g_pMaxLevel), 1, 50);
    new iLvl = clamp(g_pData[id][PD_LEVEL], 1, iMaxLvl);
    new bool:bLeveledUp = false;

    if (g_pData[id][PD_XP] < 0) {
        g_pData[id][PD_XP] = 0;
    }

    while (iLvl < iMaxLvl) {
        new iNeed = GetXpRequiredForLevel(iLvl);
        if (g_pData[id][PD_XP] >= iNeed) {
            g_pData[id][PD_XP] -= iNeed;
            iLvl++;
            bLeveledUp = true;
        } else {
            break;
        }
    }

    if (iLvl >= iMaxLvl) {
        iLvl = iMaxLvl;
        new iCapXp = GetXpRequiredForLevel(iMaxLvl);
        if (g_pData[id][PD_XP] > iCapXp) g_pData[id][PD_XP] = iCapXp;
    }

    g_pData[id][PD_LEVEL] = iLvl;

    if (bLeveledUp) {
        new szRank[32];
        GetPlayerRankName(id, szRank, charsmax(szRank));
        client_print_color(0, print_team_default,
            "^4[РЎРµСЂРІРµСЂ] ^3%n ^1РґРѕСЃС‚РёРі ^4%d СѓСЂРѕРІРЅСЏ ^1(Р—РІР°РЅРёРµ: ^4%s^1)!", id, iLvl, szRank);
        CheckAchievements(id);
        SavePlayerFull(id);
    }
}

AwardXp(const id, iAmount, const szReason[], const bool:bAllowBoost) {
    if (get_pcvar_num(g_pRpgEnable) <= 0 || iAmount <= 0) return;
    if (IsPlayerExcluded(id)) return;

    if (bAllowBoost && g_pData[id][PD_XP_BOOST_ACTIVE] > 0 && g_pData[id][PD_XP_BOOST_USES] > 0) {
        iAmount *= 2;
        g_pData[id][PD_XP_BOOST_USES]--;
        if (g_pData[id][PD_XP_BOOST_USES] <= 0) {
            g_pData[id][PD_XP_BOOST_USES] = 0;
            g_pData[id][PD_XP_BOOST_ACTIVE] = 0;
            client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р”РµР№СЃС‚РІРёРµ XP Boost Р·Р°РІРµСЂС€РµРЅРѕ.");
        }
    }

    g_pData[id][PD_XP] += iAmount;
    MarkDirty(id);
    RecalculateLevel(id);
    LogEvent("XP +%d (%s) -> %s, СѓСЂ. %d", iAmount, szReason, g_szSteamId[id], g_pData[id][PD_LEVEL]);
}

PenaltyXp(const id, const iAmount, const szReason[]) {
    if (get_pcvar_num(g_pRpgEnable) <= 0 || iAmount <= 0) return;
    if (IsPlayerExcluded(id)) return;

    g_pData[id][PD_XP] -= iAmount;
    if (g_pData[id][PD_XP] < 0) {
        g_pData[id][PD_XP] = 0;
    }
    MarkDirty(id);
    RecalculateLevel(id);
    LogEvent("XP -%d (%s) -> %s, СѓСЂ. %d", iAmount, szReason, g_szSteamId[id], g_pData[id][PD_LEVEL]);
}

AwardCoins(const id, const iAmount, const szType[], const szReason[], const szActor[]) {
    if (get_pcvar_num(g_pCoinsEnable) <= 0 || iAmount <= 0) return;
    if (IsPlayerExcluded(id)) return;

    new iBefore = g_pData[id][PD_COINS];
    g_pData[id][PD_COINS] += iAmount;
    new iAfter = g_pData[id][PD_COINS];
    MarkDirty(id);

    RecordTransaction(id, szType, iAmount, iBefore, iAfter, szReason, szActor);
    CheckAchievements(id);
}

bool:SpendCoins(const id, const iAmount, const szType[], const szReason[], const szActor[]) {
    if (iAmount <= 0) return true;
    if (g_pData[id][PD_COINS] < iAmount) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РќРµРґРѕСЃС‚Р°С‚РѕС‡РЅРѕ BioCoins (РЅСѓР¶РЅРѕ ^4%d^1, Сѓ РІР°СЃ ^4%d^1).",
            iAmount, g_pData[id][PD_COINS]);
        return false;
    }

    new iBefore = g_pData[id][PD_COINS];
    g_pData[id][PD_COINS] -= iAmount;
    new iAfter = g_pData[id][PD_COINS];

    RecordTransaction(id, szType, -iAmount, iBefore, iAfter, szReason, szActor);
    SavePlayerFull(id);
    return true;
}

RecordTransaction(const id, const szType[], const iDelta, const iBefore, const iAfter, const szReason[], const szActor[]) {
    if (!g_bSqlReady || !g_szSteamId[id][0] || IsPlayerExcluded(id)) return;

    new szEscReason[128], szEscActor[64], szEscType[32];
    copy(szEscReason, charsmax(szEscReason), szReason);
    copy(szEscActor, charsmax(szEscActor), szActor);
    copy(szEscType, charsmax(szEscType), szType);
    SQL_QuoteString(Empty_Handle, szEscReason, charsmax(szEscReason), szReason);
    SQL_QuoteString(Empty_Handle, szEscActor, charsmax(szEscActor), szActor);

    new szQuery[512];
    formatex(szQuery, charsmax(szQuery),
        "INSERT INTO bioze_transactions (steamid, op_type, delta_coins, coins_before, coins_after, reason, actor, created_at) "
        "VALUES ('%s', '%s', %d, %d, %d, '%s', '%s', %d);",
        g_szSteamId[id], szEscType, iDelta, iBefore, iAfter, szEscReason, szEscActor, get_systime()
    );
    SQL_ThreadQuery(g_hSqlTuple, "Query_Ignore", szQuery);
}

GetPlayerRankName(const id, szOut[], const iMaxLen) {
    new iLvl = clamp(g_pData[id][PD_LEVEL], 1, 50);
    new iIdx = ((iLvl - 1) * (sizeof(g_szRanks) - 1)) / 49;
    copy(szOut, iMaxLen, g_szRanks[clamp(iIdx, 0, sizeof(g_szRanks) - 1)]);
}

TryPrestige(const id) {
    new iMaxLvl = clamp(get_pcvar_num(g_pMaxLevel), 1, 50);
    new iMaxPrest = clamp(get_pcvar_num(g_pMaxPrestige), 0, 10);

    if (g_pData[id][PD_PRESTIGE] >= iMaxPrest) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р”РѕСЃС‚РёРіРЅСѓС‚ РјР°РєСЃРёРјР°Р»СЊРЅС‹Р№ РїСЂРµСЃС‚РёР¶ (%d).", iMaxPrest);
        return;
    }
    if (g_pData[id][PD_LEVEL] < iMaxLvl) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р”Р»СЏ РїСЂРµСЃС‚РёР¶Р° РЅСѓР¶РµРЅ %d СѓСЂРѕРІРµРЅСЊ (СЃРµР№С‡Р°СЃ %d).",
            iMaxLvl, g_pData[id][PD_LEVEL]);
        return;
    }

    if (!g_bConfirmPrestige[id]) {
        g_bConfirmPrestige[id] = true;
        client_print_color(id, print_team_default,
            "^4[РЎРµСЂРІРµСЂ] ^1РЈСЂРѕРІРµРЅСЊ Рё XP СЃР±СЂРѕСЃСЏС‚СЃСЏ РЅР° 1, РЅРѕ СЃРѕС…СЂР°РЅСЏС‚СЃСЏ BioCoins, VIP, РёРЅРІРµРЅС‚Р°СЂСЊ Рё РґРѕСЃС‚РёР¶РµРЅРёСЏ. РџРѕРІС‚РѕСЂРёС‚Рµ /prestige РґР»СЏ РїРѕРґС‚РІРµСЂР¶РґРµРЅРёСЏ.");
        return;
    }

    g_bConfirmPrestige[id] = false;
    g_pData[id][PD_PRESTIGE]++;
    g_pData[id][PD_LEVEL] = 1;
    g_pData[id][PD_XP] = 0;

    new iBonusCoins = 50 * g_pData[id][PD_PRESTIGE];
    AwardCoins(id, iBonusCoins, "prestige", "РЅР°РіСЂР°РґР° Р·Р° РїРѕРІС‹С€РµРЅРёРµ РїСЂРµСЃС‚РёР¶Р°", "system");
    CheckAchievements(id);
    SavePlayerFull(id);

    client_print_color(0, print_team_default,
        "^4[РЎРµСЂРІРµСЂ] ^3%n ^1РїРѕРІС‹СЃРёР» РїСЂРµСЃС‚РёР¶ РґРѕ ^4%d ^1Рё РїРѕР»СѓС‡РёР» ^4+%d BioCoins^1!",
        id, g_pData[id][PD_PRESTIGE], iBonusCoins);
}

// ================= VIP-РЎРРЎРўР•РњРђ =================
bool:IsPlayerVip(const id) {
    if (get_pcvar_num(g_pVipEnable) <= 0) return false;
    if (g_pData[id][PD_VIP_TYPE] <= 0) return false;
    if (g_pData[id][PD_VIP_TYPE] == 3) return true;

    if (get_systime() >= g_pData[id][PD_VIP_EXPIRES]) {
        ExpirePlayerVip(id);
        return false;
    }
    return true;
}

GrantPlayerVip(const id, const iVipType, const iDays, const szActor[]) {
    new iNow = get_systime();
    if (iVipType == 3) {
        g_pData[id][PD_VIP_TYPE] = 3;
        g_pData[id][PD_VIP_EXPIRES] = 0;
    } else {
        new iBaseTime = (g_pData[id][PD_VIP_TYPE] > 0 && g_pData[id][PD_VIP_EXPIRES] > iNow)
            ? g_pData[id][PD_VIP_EXPIRES] : iNow;
        g_pData[id][PD_VIP_TYPE] = iVipType;
        g_pData[id][PD_VIP_EXPIRES] = iBaseTime + (iDays * 86400);
    }

    SavePlayerFull(id);
    LogEvent("VIP РІС‹РґР°РЅ/РїСЂРѕРґР»С‘РЅ РёРіСЂРѕРєСѓ %s (С‚РёРї %d, РґРЅРµР№ %d) РѕС‚ %s", g_szSteamId[id], iVipType, iDays, szActor);
}

ExpirePlayerVip(const id) {
    if (g_pData[id][PD_VIP_TYPE] <= 0) return;
    g_pData[id][PD_VIP_TYPE] = 0;
    g_pData[id][PD_VIP_EXPIRES] = 0;
    if (g_pData[id][PD_ZCLASS] == ZCLASS_VIP_HUNTER) {
        g_pData[id][PD_ZCLASS] = ZCLASS_GONOME;
    }
    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЎСЂРѕРє РґРµР№СЃС‚РІРёСЏ РІР°С€РµРіРѕ VIP-СЃС‚Р°С‚СѓСЃР° РёСЃС‚С‘Рє.");
    SavePlayerFull(id);
}

public Task_CheckVipExpiry() {
    for (new i = 1; i <= MaxClients; i++) {
        if (is_user_connected(i) && !is_user_hltv(i) && g_bLoaded[i]) {
            IsPlayerVip(i);
        }
    }
}

GetDiscountedPrice(const id, const iBasePrice) {
    if (!IsPlayerVip(id)) return iBasePrice;
    new iPct = clamp(get_pcvar_num(g_pVipDiscount), 0, 50);
    new iFinal = iBasePrice - ((iBasePrice * iPct) / 100);
    return max(1, iFinal);
}

// ================= РњРђР“РђР—РРќ, РРќР’Р•РќРўРђР Р¬ Р РџРќР’ =================
ApplyNvgVisual(const id) {
    if (!is_user_alive(id) || is_user_hltv(id)) return;
    if (g_pData[id][PD_HAS_NVG] > 0 && g_pData[id][PD_NVG_ON] > 0) {
        set_entvar(id, var_effects, get_entvar(id, var_effects) | EF_BRIGHTLIGHT);
    } else {
        set_entvar(id, var_effects, get_entvar(id, var_effects) & ~EF_BRIGHTLIGHT);
    }
}

public Cmd_ShopMenu(const id) {
    new iMenu = menu_create("\y[BioZE] РњР°РіР°Р·РёРЅ (BioCoins)", "Handler_ShopMenu");
    new szItem[128];

    if (get_pcvar_num(g_pArmorEnable) > 0) {
        new iPrice = GetDiscountedPrice(id, get_pcvar_num(g_pArmorPrice));
        formatex(szItem, charsmax(szItem), "Р—Р°С‰РёС‚Р° РѕС‚ Р·Р°СЂР°Р¶РµРЅРёСЏ \y[%d BC] \d(Р‘СЂРѕРЅСЏ: %d)", iPrice, g_pData[id][PD_ARMOR_HP]);
        menu_additem(iMenu, szItem, "1");
    }

    if (get_pcvar_num(g_pNvgEnable) > 0) {
        new iPrice = GetDiscountedPrice(id, get_pcvar_num(g_pNvgPrice));
        formatex(szItem, charsmax(szItem), "РќРѕС‡РЅРѕРµ РІРёРґРµРЅРёРµ \y[%d BC] \d(%s)", iPrice, g_pData[id][PD_HAS_NVG] ? "РљСѓРїР»РµРЅРѕ" : "РќРµС‚");
        menu_additem(iMenu, szItem, "2");
    }

    new iMedPrice = GetDiscountedPrice(id, 20);
    formatex(szItem, charsmax(szItem), "РђРїС‚РµС‡РєР° +50 HP \y[%d BC] \d(Р’ РёРЅРІ.: %d)", iMedPrice, g_pData[id][PD_MEDKITS]);
    menu_additem(iMenu, szItem, "3");

    new iBoostPrice = GetDiscountedPrice(id, 35);
    formatex(szItem, charsmax(szItem), "XP Boost (5 РїСЂРёРјРµРЅРµРЅРёР№) \y[%d BC] \d(Р’ РёРЅРІ.: %d)", iBoostPrice, g_pData[id][PD_XP_BOOST_ITEMS]);
    menu_additem(iMenu, szItem, "4");

    if (get_pcvar_num(g_pVipEnable) > 0) {
        if (g_pData[id][PD_VIP_TYPE] == 3) {
            menu_additem(iMenu, "VIP РЅР°РІСЃРµРіРґР° \y[РЈР¶Рµ РєСѓРїР»РµРЅРѕ]", "7");
        } else {
            formatex(szItem, charsmax(szItem), "VIP РЅР° 7 РґРЅРµР№ \y[%d BC]", get_pcvar_num(g_pVip7Price));
            menu_additem(iMenu, szItem, "5");
            formatex(szItem, charsmax(szItem), "VIP РЅР° 30 РґРЅРµР№ \y[%d BC]", get_pcvar_num(g_pVip30Price));
            menu_additem(iMenu, szItem, "6");
            formatex(szItem, charsmax(szItem), "VIP РЅР°РІСЃРµРіРґР° \y[%d BC]", get_pcvar_num(g_pVipPermPrice));
            menu_additem(iMenu, szItem, "7");
        }
    }

    menu_display(id, iMenu, 0);
    return PLUGIN_HANDLED;
}

public Handler_ShopMenu(const id, const iMenu, const iItem) {
    if (iItem == MENU_EXIT) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    new szInfo[8], iUnused;
    menu_item_getinfo(iMenu, iItem, iUnused, szInfo, charsmax(szInfo), "", 0, iUnused);
    new iChoice = str_to_num(szInfo);

    switch (iChoice) {
        case 1: {
            new iPrice = GetDiscountedPrice(id, get_pcvar_num(g_pArmorPrice));
            if (SpendCoins(id, iPrice, "shop_armor", "Р·Р°С‰РёС‚Р° РѕС‚ Р·Р°СЂР°Р¶РµРЅРёСЏ", "player")) {
                g_pData[id][PD_ARMOR_HP] = get_pcvar_num(g_pArmorDurability);
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р—Р°С‰РёС‚Р° СѓСЃС‚Р°РЅРѕРІР»РµРЅР°! РџСЂРѕС‡РЅРѕСЃС‚СЊ: ^4%d^1.", g_pData[id][PD_ARMOR_HP]);
            }
        }
        case 2: {
            if (g_pData[id][PD_HAS_NVG] > 0) {
                g_pData[id][PD_NVG_ON] = !g_pData[id][PD_NVG_ON];
                ApplyNvgVisual(id);
                MarkDirty(id);
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РќРѕС‡РЅРѕРµ РІРёРґРµРЅРёРµ: ^4%s^1.", g_pData[id][PD_NVG_ON] ? "Р’РљР›" : "Р’Р«РљР›");
            } else {
                new iPrice = GetDiscountedPrice(id, get_pcvar_num(g_pNvgPrice));
                if (SpendCoins(id, iPrice, "shop_nvg", "РїРѕРєСѓРїРєР° РџРќР’", "player")) {
                    g_pData[id][PD_HAS_NVG] = 1;
                    g_pData[id][PD_NVG_ON] = 1;
                    ApplyNvgVisual(id);
                    SavePlayerFull(id);
                    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РџРќР’ РєСѓРїР»РµРЅРѕ Рё РІРєР»СЋС‡РµРЅРѕ!");
                }
            }
        }
        case 3: {
            new iPrice = GetDiscountedPrice(id, 20);
            if (SpendCoins(id, iPrice, "shop_medkit", "РїРѕРєСѓРїРєР° Р°РїС‚РµС‡РєРё", "player")) {
                g_pData[id][PD_MEDKITS]++;
                SavePlayerFull(id);
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РђРїС‚РµС‡РєР° РґРѕР±Р°РІР»РµРЅР° РІ РёРЅРІРµРЅС‚Р°СЂСЊ (/inventory).");
            }
        }
        case 4: {
            new iPrice = GetDiscountedPrice(id, 35);
            if (SpendCoins(id, iPrice, "shop_xpboost", "РїРѕРєСѓРїРєР° XP Boost", "player")) {
                g_pData[id][PD_XP_BOOST_ITEMS]++;
                SavePlayerFull(id);
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1XP Boost РґРѕР±Р°РІР»РµРЅ РІ РёРЅРІРµРЅС‚Р°СЂСЊ (/inventory).");
            }
        }
        case 5: {
            if (g_pData[id][PD_VIP_TYPE] == 3) {
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈ РІР°СЃ СѓР¶Рµ РєСѓРїР»РµРЅ ^4VIP РЅР°РІСЃРµРіРґР°^1.");
            } else {
                new iPrice = get_pcvar_num(g_pVip7Price);
                if (SpendCoins(id, iPrice, "vip_7d", "РїРѕРєСѓРїРєР° VIP 7 РґРЅРµР№", "player")) {
                    GrantPlayerVip(id, 1, 7, "shop");
                    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’С‹РґР°РЅ VIP РЅР° 7 РґРЅРµР№!");
                }
            }
        }
        case 6: {
            if (g_pData[id][PD_VIP_TYPE] == 3) {
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈ РІР°СЃ СѓР¶Рµ РєСѓРїР»РµРЅ ^4VIP РЅР°РІСЃРµРіРґР°^1.");
            } else {
                new iPrice = get_pcvar_num(g_pVip30Price);
                if (SpendCoins(id, iPrice, "vip_30d", "РїРѕРєСѓРїРєР° VIP 30 РґРЅРµР№", "player")) {
                    GrantPlayerVip(id, 2, 30, "shop");
                    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’С‹РґР°РЅ VIP РЅР° 30 РґРЅРµР№!");
                }
            }
        }
        case 7: {
            if (g_pData[id][PD_VIP_TYPE] == 3) {
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈ РІР°СЃ СѓР¶Рµ Р°РєС‚РёРІРµРЅ ^4VIP РЅР°РІСЃРµРіРґР°^1.");
            } else {
                new iPrice = get_pcvar_num(g_pVipPermPrice);
                if (SpendCoins(id, iPrice, "vip_perm", "РїРѕРєСѓРїРєР° VIP РЅР°РІСЃРµРіРґР°", "player")) {
                    GrantPlayerVip(id, 3, 0, "shop");
                    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’С‹РґР°РЅ VIP РЅР°РІСЃРµРіРґР°!");
                }
            }
        }
    }

    menu_destroy(iMenu);
    return PLUGIN_HANDLED;
}

public Cmd_InventoryMenu(const id) {
    new iMenu = menu_create("\y[BioZE] РРЅРІРµРЅС‚Р°СЂСЊ", "Handler_InventoryMenu");
    new szItem[140];

    formatex(szItem, charsmax(szItem), "Р—Р°С‰РёС‚Р° РѕС‚ Р·Р°СЂР°Р¶РµРЅРёСЏ: \y%d РµРґ.", g_pData[id][PD_ARMOR_HP]);
    menu_additem(iMenu, szItem, "0");

    formatex(szItem, charsmax(szItem), "РџРќР’: \y%s \d(РЅР°Р¶РјРё РґР»СЏ РїРµСЂРµРєР».)", g_pData[id][PD_HAS_NVG] ? (g_pData[id][PD_NVG_ON] ? "Р’РљР›" : "Р’Р«РљР›") : "РќРµС‚");
    menu_additem(iMenu, szItem, "1");

    formatex(szItem, charsmax(szItem), "РСЃРїРѕР»СЊР·РѕРІР°С‚СЊ Р°РїС‚РµС‡РєСѓ (+50 HP) \y[x%d]", g_pData[id][PD_MEDKITS]);
    menu_additem(iMenu, szItem, "2");

    formatex(szItem, charsmax(szItem), "РђРєС‚РёРІРёСЂРѕРІР°С‚СЊ XP Boost \y[x%d] \d(РђРєС‚РёРІРЅРѕ: %d)",
        g_pData[id][PD_XP_BOOST_ITEMS], g_pData[id][PD_XP_BOOST_USES]);
    menu_additem(iMenu, szItem, "3");

    menu_display(id, iMenu, 0);
    return PLUGIN_HANDLED;
}

public Handler_InventoryMenu(const id, const iMenu, const iItem) {
    if (iItem == MENU_EXIT) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    new szInfo[8], iUnused;
    menu_item_getinfo(iMenu, iItem, iUnused, szInfo, charsmax(szInfo), "", 0, iUnused);

    switch (str_to_num(szInfo)) {
        case 1: {
            if (g_pData[id][PD_HAS_NVG] > 0) {
                g_pData[id][PD_NVG_ON] = !g_pData[id][PD_NVG_ON];
                ApplyNvgVisual(id);
                MarkDirty(id);
            }
        }
        case 2: {
            if (g_pData[id][PD_MEDKITS] > 0 && is_user_alive(id)) {
                g_pData[id][PD_MEDKITS]--;
                new Float:flHp = Float:get_entvar(id, var_health) + 50.0;
                new Float:flMax = Float:get_entvar(id, var_max_health);
                set_entvar(id, var_health, floatmin(flHp, max(flMax, 100.0)));
                MarkDirty(id);
                client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РђРїС‚РµС‡РєР° РёСЃРїРѕР»СЊР·РѕРІР°РЅР°!");
            }
        }
        case 3: {
            if (g_pData[id][PD_XP_BOOST_ITEMS] > 0) {
                g_pData[id][PD_XP_BOOST_ITEMS]--;
                g_pData[id][PD_XP_BOOST_ACTIVE] = 1;
                g_pData[id][PD_XP_BOOST_USES] += 5;
                MarkDirty(id);
                client_print_color(id, print_team_default,
                    "^4[РЎРµСЂРІРµСЂ] ^1XP Boost Р°РєС‚РёРІРёСЂРѕРІР°РЅ! РћСЃС‚Р°Р»РѕСЃСЊ РїСЂРёРјРµРЅРµРЅРёР№: ^4%d^1.", g_pData[id][PD_XP_BOOST_USES]);
            }
        }
    }

    menu_destroy(iMenu);
    return PLUGIN_HANDLED;
}

// ================= Р”РћРЎРўРР–Р•РќРРЇ Р Р—РђР”РђРќРРЇ =================
GetTimeKeys(szDayKey[], const iDayLen, szWeekKey[], const iWeekLen) {
    new iOffset = get_pcvar_num(g_pTzOffset) * 3600;
    new iLocalTime = get_systime() + iOffset;

    format_time(szDayKey, iDayLen, "%Y-%m-%d", iLocalTime);
    format_time(szWeekKey, iWeekLen, "%G-W%V", iLocalTime);
}

EnsureQuestsFresh(const id) {
    if (get_pcvar_num(g_pQuestsEnable) <= 0) return;

    new szCurDay[16], szCurWeek[16];
    GetTimeKeys(szCurDay, charsmax(szCurDay), szCurWeek, charsmax(szCurWeek));

    if (!equal(g_szQuestDayKey[id], szCurDay)) {
        copy(g_szQuestDayKey[id], charsmax(g_szQuestDayKey[]), szCurDay);
        for (new q = 0; q < MAX_QUEST_COUNT; q++) {
            if (!g_bQuestWeekly[q]) {
                g_iQuestProgress[id][q] = 0;
                g_iQuestDone[id][q] = 0;
            }
        }
        MarkDirty(id);
    }

    if (!equal(g_szQuestWeekKey[id], szCurWeek)) {
        copy(g_szQuestWeekKey[id], charsmax(g_szQuestWeekKey[]), szCurWeek);
        for (new q = 0; q < MAX_QUEST_COUNT; q++) {
            if (g_bQuestWeekly[q]) {
                g_iQuestProgress[id][q] = 0;
                g_iQuestDone[id][q] = 0;
            }
        }
        MarkDirty(id);
    }
}

AdvanceQuest(const id, const iQuestId, const iAdd) {
    if (get_pcvar_num(g_pQuestsEnable) <= 0 || iAdd <= 0) return;
    if (iQuestId < 0 || iQuestId >= MAX_QUEST_COUNT) return;
    if (IsPlayerExcluded(id)) return;

    EnsureQuestsFresh(id);
    if (g_iQuestDone[id][iQuestId]) return;

    new Float:flNow = get_gametime();
    if (flNow - g_flLastQuestReward[id] < QUEST_CD && g_iQuestProgress[id][iQuestId] + iAdd >= g_iQuestTarget[iQuestId]) {
        return;
    }

    g_iQuestProgress[id][iQuestId] += iAdd;
    MarkDirty(id);

    if (g_iQuestProgress[id][iQuestId] >= g_iQuestTarget[iQuestId]) {
        g_flLastQuestReward[id] = flNow;
        g_iQuestProgress[id][iQuestId] = g_iQuestTarget[iQuestId];
        g_iQuestDone[id][iQuestId] = 1;

        AwardXp(id, g_iQuestXpReward[iQuestId], "РІС‹РїРѕР»РЅРµРЅРёРµ Р·Р°РґР°РЅРёСЏ", false);
        AwardCoins(id, g_iQuestCoinReward[iQuestId], "quest", "РІС‹РїРѕР»РЅРµРЅРёРµ Р·Р°РґР°РЅРёСЏ", "system");

        client_print_color(id, print_team_default,
            "^4[Р—Р°РґР°РЅРёРµ] ^1Р’С‹РїРѕР»РЅРµРЅРѕ ^4В«%sВ»^1! РќР°РіСЂР°РґР°: ^4+%d XP ^1Рё ^4+%d BioCoins^1.",
            g_szQuestTitle[iQuestId], g_iQuestXpReward[iQuestId], g_iQuestCoinReward[iQuestId]);
        SavePlayerFull(id);
    }
}

CheckAchievements(const id) {
    if (get_pcvar_num(g_pRpgEnable) <= 0 || IsPlayerExcluded(id)) return;

    new iVals[MAX_ACH_COUNT];
    iVals[ACH_INFECT_1]   = g_pData[id][PD_INFECTIONS];
    iVals[ACH_INFECT_25]  = g_pData[id][PD_INFECTIONS];
    iVals[ACH_ESCAPE_1]   = g_pData[id][PD_ESCAPES];
    iVals[ACH_ESCAPE_15]  = g_pData[id][PD_ESCAPES];
    iVals[ACH_KILL_10]    = g_pData[id][PD_KILLS];
    iVals[ACH_LVL_10]     = g_pData[id][PD_LEVEL];
    iVals[ACH_LVL_50]     = g_pData[id][PD_LEVEL];
    iVals[ACH_PRESTIGE_1] = g_pData[id][PD_PRESTIGE];

    for (new a = 0; a < MAX_ACH_COUNT; a++) {
        g_iAchProgress[id][a] = min(iVals[a], g_iAchTarget[a]);
        if (!g_iAchDone[id][a] && iVals[a] >= g_iAchTarget[a]) {
            g_iAchDone[id][a] = 1;
            AwardXp(id, g_iAchXpReward[a], "РґРѕСЃС‚РёР¶РµРЅРёРµ", false);
            AwardCoins(id, g_iAchCoinReward[a], "achievement", "РґРѕСЃС‚РёР¶РµРЅРёРµ", "system");

            client_print_color(0, print_team_default,
                "^4[Р”РѕСЃС‚РёР¶РµРЅРёРµ] ^3%n ^1РїРѕР»СѓС‡РёР» ^4В«%sВ» ^1(+%d XP, +%d BioCoins)!",
                id, g_szAchTitle[a], g_iAchXpReward[a], g_iAchCoinReward[a]);
            SavePlayerFull(id);
        }
    }
}

// ================= РњР•РќР®, РђР”РњРРќ-РњР•РќР®, Р§РђРў Р РљРћРњРђРќР”Р« РР“Р РћРљРђ =================
public Cmd_MainMenu(const id) {
    new iMenu = menu_create("\yBiohazard Zombie Escape вЂ” Р“Р»Р°РІРЅРѕРµ РјРµРЅСЋ", "Handler_MainMenu");
    menu_additem(iMenu, "Р’С‹Р±РѕСЂ РєР»Р°СЃСЃР° Р·РѕРјР±Рё", "1");
    menu_additem(iMenu, "РњР°РіР°Р·РёРЅ", "2");
    menu_additem(iMenu, "РРЅРІРµРЅС‚Р°СЂСЊ", "3");
    menu_additem(iMenu, "РџСЂРѕС„РёР»СЊ", "4");
    menu_additem(iMenu, "Р”РѕСЃС‚РёР¶РµРЅРёСЏ", "5");
    menu_additem(iMenu, "Р—Р°РґР°РЅРёСЏ", "6");
    menu_additem(iMenu, "РўРѕРїС‹", "7");
    menu_additem(iMenu, "VIP", "8");
    menu_additem(iMenu, "РџСЂРµСЃС‚РёР¶", "9");
    menu_additem(iMenu, "РќР°СЃС‚СЂРѕР№РєРё", "10");
    menu_additem(iMenu, "РРЅС„РѕСЂРјР°С†РёСЏ", "11");
    if (access(id, ADMIN_BAN) || access(id, ADMIN_RCON)) {
        menu_additem(iMenu, "\rРђРґРјРёРЅРёСЃС‚СЂРёСЂРѕРІР°РЅРёРµ", "12");
    }
    menu_display(id, iMenu, 0);
    return PLUGIN_HANDLED;
}

public Handler_MainMenu(const id, const iMenu, const iItem) {
    if (iItem == MENU_EXIT) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    new szInfo[8], iUnused;
    menu_item_getinfo(iMenu, iItem, iUnused, szInfo, charsmax(szInfo), "", 0, iUnused);
    menu_destroy(iMenu);

    switch (str_to_num(szInfo)) {
        case 1: Cmd_ClassMenu(id);
        case 2: Cmd_ShopMenu(id);
        case 3: Cmd_InventoryMenu(id);
        case 4: Cmd_Profile(id);
        case 5: Cmd_Achievements(id);
        case 6: Cmd_Quests(id);
        case 7: Cmd_TopMenu(id);
        case 8: Cmd_VipInfo(id);
        case 9: TryPrestige(id);
        case 10: Cmd_InventoryMenu(id);
        case 11: client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’РµСЂСЃРёСЏ %s. РљР»Р°РІРёС€Р° M вЂ” РјРµРЅСЋ, /shop, /me, /top, /quests.", VERSION);
        case 12: Cmd_AdminMenu(id);
    }
    return PLUGIN_HANDLED;
}

public Cmd_AdminMenu(const id) {
    if (!access(id, ADMIN_BAN) && !access(id, ADMIN_RCON)) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РќРµРґРѕСЃС‚Р°С‚РѕС‡РЅРѕ РїСЂР°РІ РґР»СЏ Р°РґРјРёРЅРёСЃС‚СЂРёСЂРѕРІР°РЅРёСЏ.");
        return PLUGIN_HANDLED;
    }

    new iTarget = g_iAdminTargetId[id];
    if (!iTarget || !is_user_connected(iTarget) || is_user_hltv(iTarget)) {
        iTarget = id;
        g_iAdminTargetId[id] = id;
    }

    new szTitle[128];
    formatex(szTitle, charsmax(szTitle), "\y[BioZE] РђРґРјРёРЅРёСЃС‚СЂРёСЂРѕРІР°РЅРёРµ \d(Р¦РµР»СЊ: %n)", iTarget);
    new iMenu = menu_create(szTitle, "Handler_AdminMenu");

    menu_additem(iMenu, "Р’С‹РґР°С‚СЊ XP (+25)", "1");
    menu_additem(iMenu, "РЈСЃС‚Р°РЅРѕРІРёС‚СЊ XP (0)", "2");
    menu_additem(iMenu, "Р’С‹РґР°С‚СЊ Coins (+50)", "3");
    menu_additem(iMenu, "РЈСЃС‚Р°РЅРѕРІРёС‚СЊ Coins (100)", "4");
    menu_additem(iMenu, "РЈСЃС‚Р°РЅРѕРІРёС‚СЊ СѓСЂРѕРІРµРЅСЊ (+1)", "5");
    menu_additem(iMenu, "РЈСЃС‚Р°РЅРѕРІРёС‚СЊ РїСЂРµСЃС‚РёР¶ (+1)", "6");
    menu_additem(iMenu, "Р’С‹РґР°С‚СЊ VIP (7Рґ)", "7");
    menu_additem(iMenu, "РџСЂРѕРґР»РёС‚СЊ VIP (+7Рґ)", "8");
    menu_additem(iMenu, "РЎРЅСЏС‚СЊ VIP", "9");
    menu_additem(iMenu, "РџСЂРѕС„РёР»СЊ РёРіСЂРѕРєР°", "10");
    menu_additem(iMenu, "РЎР±СЂРѕСЃРёС‚СЊ РїСЂРѕС„РёР»СЊ", "11");
    menu_additem(iMenu, "РЎС‚Р°С‚СѓСЃ СЃРµСЂРІРµСЂР°", "12");

    menu_display(id, iMenu, 0);
    return PLUGIN_HANDLED;
}

public Handler_AdminMenu(const id, const iMenu, const iItem) {
    if (!access(id, ADMIN_BAN) && !access(id, ADMIN_RCON)) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    if (iItem == MENU_EXIT) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    new szInfo[8], iUnused;
    menu_item_getinfo(iMenu, iItem, iUnused, szInfo, charsmax(szInfo), "", 0, iUnused);
    menu_destroy(iMenu);

    new iAction = str_to_num(szInfo);
    new iTarget = g_iAdminTargetId[id];
    if (!iTarget || !is_user_connected(iTarget) || is_user_hltv(iTarget)) {
        iTarget = id;
        g_iAdminTargetId[id] = id;
    }

    switch (iAction) {
        case 1: {
            if (access(id, ADMIN_RCON)) {
                AwardXp(iTarget, 25, "Р°РґРјРёРЅ-РјРµРЅСЋ", false);
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1Р’С‹РґР°РЅРѕ ^4+25 XP ^1РёРіСЂРѕРєСѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 2: {
            if (access(id, ADMIN_RCON)) {
                g_pData[iTarget][PD_XP] = 0;
                RecalculateLevel(iTarget);
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РЈСЃС‚Р°РЅРѕРІР»РµРЅРѕ ^40 XP ^1РёРіСЂРѕРєСѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 3: {
            if (access(id, ADMIN_RCON)) {
                AwardCoins(iTarget, 50, "admin_menu", "РІС‹РґР°С‡Р° С‡РµСЂРµР· Р°РґРјРёРЅ-РјРµРЅСЋ", "admin");
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1Р’С‹РґР°РЅРѕ ^4+50 Coins ^1РёРіСЂРѕРєСѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 4: {
            if (access(id, ADMIN_RCON)) {
                new iOld = g_pData[iTarget][PD_COINS];
                g_pData[iTarget][PD_COINS] = 100;
                RecordTransaction(iTarget, "admin_menu_set", 100 - iOld, iOld, 100, "СѓСЃС‚Р°РЅРѕРІРєР° Р±Р°Р»Р°РЅСЃР° С‡РµСЂРµР· РјРµРЅСЋ", "admin");
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1Р‘Р°Р»Р°РЅСЃ ^3%n ^1СѓСЃС‚Р°РЅРѕРІР»РµРЅ РІ ^4100 Coins^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 5: {
            if (access(id, ADMIN_RCON)) {
                new iMaxLvl = clamp(get_pcvar_num(g_pMaxLevel), 1, 50);
                g_pData[iTarget][PD_LEVEL] = clamp(g_pData[iTarget][PD_LEVEL] + 1, 1, iMaxLvl);
                g_pData[iTarget][PD_XP] = 0;
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РЈСЂРѕРІРµРЅСЊ ^3%n ^1С‚РµРїРµСЂСЊ ^4%d^1.", iTarget, g_pData[iTarget][PD_LEVEL]);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 6: {
            if (access(id, ADMIN_RCON)) {
                new iMaxPr = clamp(get_pcvar_num(g_pMaxPrestige), 0, 10);
                g_pData[iTarget][PD_PRESTIGE] = clamp(g_pData[iTarget][PD_PRESTIGE] + 1, 0, iMaxPr);
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РџСЂРµСЃС‚РёР¶ ^3%n ^1С‚РµРїРµСЂСЊ ^4%d^1.", iTarget, g_pData[iTarget][PD_PRESTIGE]);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 7: {
            if (access(id, ADMIN_RCON)) {
                GrantPlayerVip(iTarget, 1, 7, "admin_menu");
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1Р’С‹РґР°РЅ VIP (7Рґ) РёРіСЂРѕРєСѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 8: {
            if (access(id, ADMIN_RCON)) {
                new iType = (g_pData[iTarget][PD_VIP_TYPE] > 0) ? g_pData[iTarget][PD_VIP_TYPE] : 1;
                GrantPlayerVip(iTarget, iType, 7, "admin_menu_extend");
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1VIP РїСЂРѕРґР»С‘РЅ РЅР° 7Рґ РёРіСЂРѕРєСѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 9: {
            if (access(id, ADMIN_RCON)) {
                ExpirePlayerVip(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1VIP СЃРЅСЏС‚ Сѓ ^3%n^1.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 10: {
            client_print(id, print_console, "[BioZE] %n (%s) | РЈСЂ: %d | РџСЂРµСЃС‚РёР¶: %d | XP: %d | Coins: %d | VIP: %d",
                iTarget, g_szSteamId[iTarget], g_pData[iTarget][PD_LEVEL], g_pData[iTarget][PD_PRESTIGE],
                g_pData[iTarget][PD_XP], g_pData[iTarget][PD_COINS], g_pData[iTarget][PD_VIP_TYPE]);
            client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РџСЂРѕС„РёР»СЊ ^3%n ^1РІС‹РІРµРґРµРЅ РІ РєРѕРЅСЃРѕР»СЊ.", iTarget);
        }
        case 11: {
            if (access(id, ADMIN_RCON)) {
                new szSavedSteam[36], iSavedSess;
                copy(szSavedSteam, charsmax(szSavedSteam), g_szSteamId[iTarget]);
                iSavedSess = g_pData[iTarget][PD_SESSION_ID];

                ResetPlayerSlot(iTarget);
                copy(g_szSteamId[iTarget], charsmax(g_szSteamId[]), szSavedSteam);
                g_pData[iTarget][PD_SESSION_ID] = iSavedSess;
                g_bLoaded[iTarget] = true;
                SavePlayerFull(iTarget);
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РџСЂРѕС„РёР»СЊ ^3%n ^1СЃР±СЂРѕС€РµРЅ.", iTarget);
            } else {
                client_print_color(id, print_team_default, "^4[РђРґРјРёРЅ] ^1РўСЂРµР±СѓРµС‚СЃСЏ РїСЂР°РІРѕ ADMIN_RCON.");
            }
        }
        case 12: {
            client_print_color(id, print_team_default,
                "^4[РЎС‚Р°С‚СѓСЃ] ^1Р Р°СѓРЅРґ: ^4#%d ^1| РЎРѕСЃС‚.: ^4%d ^1| SQL: ^4%s ^1| Р—РѕРЅР° СЌРІР°РєСѓР°С†РёРё: ^4%s",
                g_iRoundId, g_iRoundState, g_bSqlReady ? "OK" : "WAIT/ERR", g_bEscapeZoneDetected ? "Р”Рђ" : "РќР•Рў");
        }
    }

    Cmd_AdminMenu(id);
    return PLUGIN_HANDLED;
}

public Cmd_ClassMenu(const id) {
    new iMenu = menu_create("\y[BioZE] Р’С‹Р±РѕСЂ РєР»Р°СЃСЃР° Р·РѕРјР±Рё", "Handler_ClassMenu");
    new szItem[128], szNum[4];

    for (new c = 0; c < ZombieClassId; c++) {
        if (g_bZClassVipOnly[c] && !IsPlayerVip(id)) continue;
        if (g_pData[id][PD_LEVEL] < g_iZClassReqLvl[c]) continue;

        num_to_str(c, szNum, charsmax(szNum));
        new Float:flHp = get_pcvar_float(g_pClassHp[c]);
        new Float:flSp = get_pcvar_float(g_pClassSpeed[c]);
        formatex(szItem, charsmax(szItem), "%s \d[HP %.0f | РЎРєРѕСЂ. %.0f]%s",
            g_szZClassName[c], flHp, flSp, (g_pData[id][PD_ZCLASS] == c) ? " \y[Р’С‹Р±СЂР°РЅ]" : "");
        menu_additem(iMenu, szItem, szNum);
    }

    menu_display(id, iMenu, 0);
    return PLUGIN_HANDLED;
}

public Handler_ClassMenu(const id, const iMenu, const iItem) {
    if (iItem == MENU_EXIT) {
        menu_destroy(iMenu);
        return PLUGIN_HANDLED;
    }

    new szInfo[8], iUnused;
    menu_item_getinfo(iMenu, iItem, iUnused, szInfo, charsmax(szInfo), "", 0, iUnused);
    new iClass = str_to_num(szInfo);
    menu_destroy(iMenu);

    if (iClass < 0 || iClass >= ZombieClassId) return PLUGIN_HANDLED;

    if (g_bZClassVipOnly[iClass] && !IsPlayerVip(id)) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РС‚РѕС‚ РєР»Р°СЃСЃ РґРѕСЃС‚СѓРїРµРЅ С‚РѕР»СЊРєРѕ РґР»СЏ VIP.");
        return PLUGIN_HANDLED;
    }

    g_pData[id][PD_ZCLASS] = iClass;
    MarkDirty(id);
    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’С‹Р±СЂР°РЅ РєР»Р°СЃСЃ: ^4%s^1.", g_szZClassName[iClass]);
    if (is_user_alive(id) && g_bIsZombie[id]) {
        ApplyZombieClassStats(id);
    }
    return PLUGIN_HANDLED;
}

public Cmd_Profile(const id) {
    new szRank[32];
    GetPlayerRankName(id, szRank, charsmax(szRank));
    new iNeedXp = GetXpRequiredForLevel(g_pData[id][PD_LEVEL]);

    client_print_color(id, print_team_default,
        "^4[РџСЂРѕС„РёР»СЊ] ^3%n ^1| РЈСЂ.: ^4%d ^1(%s) | РџСЂРµСЃС‚РёР¶: ^4%d ^1| XP: ^4%d/%d ^1| BioCoins: ^4%d",
        id, g_pData[id][PD_LEVEL], szRank, g_pData[id][PD_PRESTIGE],
        g_pData[id][PD_XP], iNeedXp, g_pData[id][PD_COINS]);
    client_print_color(id, print_team_default,
        "^4[РЎС‚Р°С‚РёСЃС‚РёРєР°] ^1РџРѕР±РµРіРѕРІ: ^4%d ^1| Р—Р°СЂР°Р¶РµРЅРёР№: ^4%d ^1| РЈР±РёР№СЃС‚РІ: ^4%d ^1| Р Р°СѓРЅРґРѕРІ: ^4%d",
        g_pData[id][PD_ESCAPES], g_pData[id][PD_INFECTIONS], g_pData[id][PD_KILLS], g_pData[id][PD_ROUNDS]);
    return PLUGIN_HANDLED;
}

public Cmd_Coins(const id) {
    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р’Р°С€ Р±Р°Р»Р°РЅСЃ: ^4%d BioCoins^1.", g_pData[id][PD_COINS]);
    return PLUGIN_HANDLED;
}

public Cmd_VipInfo(const id) {
    if (!IsPlayerVip(id)) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈ РІР°СЃ РЅРµС‚ Р°РєС‚РёРІРЅРѕРіРѕ VIP. РћС„РѕСЂРјРёС‚СЊ РјРѕР¶РЅРѕ РІ /shop.");
        return PLUGIN_HANDLED;
    }

    if (g_pData[id][PD_VIP_TYPE] == 3) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЈ РІР°СЃ Р°РєС‚РёРІРµРЅ ^4VIP РЅР°РІСЃРµРіРґР°^1.");
    } else {
        new szDate[32];
        format_time(szDate, charsmax(szDate), "%Y-%m-%d %H:%M", g_pData[id][PD_VIP_EXPIRES]);
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1VIP Р°РєС‚РёРІРµРЅ РґРѕ: ^4%s^1.", szDate);
    }
    return PLUGIN_HANDLED;
}

public Cmd_PrestigeMenu(const id) {
    TryPrestige(id);
    return PLUGIN_HANDLED;
}

public Cmd_Achievements(const id) {
    client_print(id, print_console, "=== Р”РѕСЃС‚РёР¶РµРЅРёСЏ BioZE ===");
    for (new a = 0; a < MAX_ACH_COUNT; a++) {
        client_print(id, print_console, "%d. %s: %d/%d [%s]",
            a + 1, g_szAchTitle[a], g_iAchProgress[id][a], g_iAchTarget[a], g_iAchDone[id][a] ? "Р’Р«РџРћР›РќР•РќРћ" : "РІ РїСЂРѕС†РµСЃСЃРµ");
    }
    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЎРїРёСЃРѕРє РґРѕСЃС‚РёР¶РµРЅРёР№ РІС‹РІРµРґРµРЅ РІ РєРѕРЅСЃРѕР»СЊ (~).");
    return PLUGIN_HANDLED;
}

public Cmd_Quests(const id) {
    EnsureQuestsFresh(id);
    client_print(id, print_console, "=== Р•Р¶РµРґРЅРµРІРЅС‹Рµ Рё РµР¶РµРЅРµРґРµР»СЊРЅС‹Рµ Р·Р°РґР°РЅРёСЏ BioZE ===");
    for (new q = 0; q < MAX_QUEST_COUNT; q++) {
        client_print(id, print_console, "%d. %s: %d/%d [%s]",
            q + 1, g_szQuestTitle[q], g_iQuestProgress[id][q], g_iQuestTarget[q], g_iQuestDone[id][q] ? "Р“РћРўРћР’Рћ" : "РІ РїСЂРѕС†РµСЃСЃРµ");
    }
    client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1РЎРїРёСЃРѕРє Р·Р°РґР°РЅРёР№ РІС‹РІРµРґРµРЅ РІ РєРѕРЅСЃРѕР»СЊ (~).");
    return PLUGIN_HANDLED;
}

public Cmd_TopMenu(const id) {
    if (!g_bSqlReady) {
        client_print_color(id, print_team_default, "^4[РЎРµСЂРІРµСЂ] ^1Р‘Р°Р·Р° РґР°РЅРЅС‹С… РЅРµРґРѕСЃС‚СѓРїРЅР°.");
        return PLUGIN_HANDLED;
    }

    new iData[1];
    iData[0] = id;
    SQL_ThreadQuery(g_hSqlTuple, "Query_TopEscapes",
        "SELECT name, escapes, xp, coins, prestige FROM bioze_players ORDER BY prestige DESC, escapes DESC, xp DESC LIMIT 10;",
        iData, sizeof(iData));
    return PLUGIN_HANDLED;
}

public Query_TopEscapes(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    new id = iData[0];
    if (!is_user_connected(id) || iFailState != TQUERY_SUCCESS) return;

    new szMotd[2048], iLen;
    iLen += formatex(szMotd[iLen], charsmax(szMotd) - iLen,
        "<html><body style='background:#10141c;color:#e5e7eb;font-family:Arial;padding:14px;'>"
        "<h2 style='color:#34d399;'>РўРѕРї-10 Biohazard Zombie Escape</h2>"
        "<table width='100%%' cellpadding='5' style='border-collapse:collapse;'>"
        "<tr style='background:#1f2937;color:#93c5fd;'><th>#</th><th>РРіСЂРѕРє</th><th>РџСЂРµСЃС‚РёР¶</th><th>РџРѕР±РµРіРё</th><th>BioCoins</th></tr>");

    new iPos = 1, szName[64];
    while (SQL_MoreResults(hQuery)) {
        SQL_ReadResult(hQuery, 0, szName, charsmax(szName));
        iLen += formatex(szMotd[iLen], charsmax(szMotd) - iLen,
            "<tr style='border-bottom:1px solid #283244;'><td>%d</td><td>%s</td><td>%d</td><td>%d</td><td>%d</td></tr>",
            iPos++, szName, SQL_ReadResult(hQuery, 4), SQL_ReadResult(hQuery, 1), SQL_ReadResult(hQuery, 3));
        SQL_NextRow(hQuery);
    }

    formatex(szMotd[iLen], charsmax(szMotd) - iLen, "</table></body></html>");
    show_motd(id, szMotd, "РўРѕРї BioZE");
}

public Cmd_Say(const id) {
    if (is_user_hltv(id)) return PLUGIN_HANDLED;

    new szMsg[192];
    read_args(szMsg, charsmax(szMsg));
    remove_quotes(szMsg);
    trim(szMsg);

    if (!szMsg[0] || szMsg[0] == '/') return PLUGIN_HANDLED;

    new szRank[32];
    GetPlayerRankName(id, szRank, charsmax(szRank));

    if (IsPlayerVip(id)) {
        client_print_color(0, id, "^4[VIP] [РЈСЂ.%d | %s] ^3%n^4: %s",
            g_pData[id][PD_LEVEL], szRank, id, szMsg);
    } else {
        client_print_color(0, id, "^4[РЈСЂ.%d | %s] ^3%n^1: %s",
            g_pData[id][PD_LEVEL], szRank, id, szMsg);
    }
    return PLUGIN_HANDLED;
}

// ================= РђР”РњРРќРРЎРўР РђРўРР’РќР«Р• РљРћРњРђРќР”Р« =================
public Cmd_AdminGiveXp(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    new iAmt = max(0, str_to_num(szVal));
    AwardXp(iTarget, iAmt, "РІС‹РґР°С‡Р° Р°РґРјРёРЅРѕРј", false);
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] Р’С‹РґР°РЅРѕ %d XP РёРіСЂРѕРєСѓ %n.", iAmt, iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminSetXp(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    g_pData[iTarget][PD_XP] = max(0, str_to_num(szVal));
    RecalculateLevel(iTarget);
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] РЈСЃС‚Р°РЅРѕРІР»РµРЅРѕ XP РёРіСЂРѕРєСѓ %n.", iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminGiveCoins(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    new iAmt = max(0, str_to_num(szVal));
    AwardCoins(iTarget, iAmt, "admin_give", "РІС‹РґР°С‡Р° Р°РґРјРёРЅРёСЃС‚СЂР°С‚РѕСЂРѕРј", "admin");
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] Р’С‹РґР°РЅРѕ %d BioCoins РёРіСЂРѕРєСѓ %n.", iAmt, iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminSetCoins(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    new iNewBal = max(0, str_to_num(szVal));
    new iOldBal = g_pData[iTarget][PD_COINS];
    g_pData[iTarget][PD_COINS] = iNewBal;
    RecordTransaction(iTarget, "admin_set", iNewBal - iOldBal, iOldBal, iNewBal, "СѓСЃС‚Р°РЅРѕРІРєР° Р±Р°Р»Р°РЅСЃР°", "admin");
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] РЈСЃС‚Р°РЅРѕРІР»РµРЅ Р±Р°Р»Р°РЅСЃ %d BioCoins РґР»СЏ %n.", iNewBal, iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminSetLevel(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    g_pData[iTarget][PD_LEVEL] = clamp(str_to_num(szVal), 1, clamp(get_pcvar_num(g_pMaxLevel), 1, 50));
    g_pData[iTarget][PD_XP] = 0;
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] РЈСЃС‚Р°РЅРѕРІР»РµРЅ СѓСЂРѕРІРµРЅСЊ %d РґР»СЏ %n.", g_pData[iTarget][PD_LEVEL], iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminSetPrestige(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szVal[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szVal, charsmax(szVal));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    g_pData[iTarget][PD_PRESTIGE] = clamp(str_to_num(szVal), 0, clamp(get_pcvar_num(g_pMaxPrestige), 0, 10));
    SavePlayerFull(iTarget);
    console_print(id, "[BioZE] РЈСЃС‚Р°РЅРѕРІР»РµРЅ РїСЂРµСЃС‚РёР¶ %d РґР»СЏ %n.", g_pData[iTarget][PD_PRESTIGE], iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminGiveVip(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szType[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szType, charsmax(szType));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    if (equali(szType, "perm")) {
        GrantPlayerVip(iTarget, 3, 0, "admin");
        console_print(id, "[BioZE] Р’С‹РґР°РЅ VIP РЅР°РІСЃРµРіРґР° РёРіСЂРѕРєСѓ %n.", iTarget);
    } else {
        new iDays = max(1, str_to_num(szType));
        new iVipType = (iDays >= 25) ? 2 : 1;
        GrantPlayerVip(iTarget, iVipType, iDays, "admin");
        console_print(id, "[BioZE] Р’С‹РґР°РЅ VIP РЅР° %d РґРЅ. РёРіСЂРѕРєСѓ %n.", iDays, iTarget);
    }
    return PLUGIN_HANDLED;
}

public Cmd_AdminExtendVip(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 3)) return PLUGIN_HANDLED;
    new szTarget[32], szDays[16];
    read_argv(1, szTarget, charsmax(szTarget));
    read_argv(2, szDays, charsmax(szDays));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    new iDays = max(1, str_to_num(szDays));
    if (g_pData[iTarget][PD_VIP_TYPE] == 3) {
        console_print(id, "[BioZE] РЈ РёРіСЂРѕРєР° %n СѓР¶Рµ VIP РЅР°РІСЃРµРіРґР°.", iTarget);
        return PLUGIN_HANDLED;
    }
    new iType = (g_pData[iTarget][PD_VIP_TYPE] > 0) ? g_pData[iTarget][PD_VIP_TYPE] : ((iDays >= 25) ? 2 : 1);
    GrantPlayerVip(iTarget, iType, iDays, "admin_extend");
    console_print(id, "[BioZE] VIP РїСЂРѕРґР»С‘РЅ РЅР° %d РґРЅ. РёРіСЂРѕРєСѓ %n.", iDays, iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminRevokeVip(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 2)) return PLUGIN_HANDLED;
    new szTarget[32];
    read_argv(1, szTarget, charsmax(szTarget));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    ExpirePlayerVip(iTarget);
    console_print(id, "[BioZE] VIP СЃРЅСЏС‚ Сѓ РёРіСЂРѕРєР° %n.", iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminProfile(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 2)) return PLUGIN_HANDLED;
    new szTarget[32];
    read_argv(1, szTarget, charsmax(szTarget));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    console_print(id, "[BioZE] %n (%s) | РЈСЂ: %d | РџСЂРµСЃС‚РёР¶: %d | XP: %d | Coins: %d | VIP: %d",
        iTarget, g_szSteamId[iTarget], g_pData[iTarget][PD_LEVEL], g_pData[iTarget][PD_PRESTIGE],
        g_pData[iTarget][PD_XP], g_pData[iTarget][PD_COINS], g_pData[iTarget][PD_VIP_TYPE]);
    return PLUGIN_HANDLED;
}

public Cmd_AdminResetProfile(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 2)) return PLUGIN_HANDLED;
    new szTarget[32];
    read_argv(1, szTarget, charsmax(szTarget));
    new iTarget = cmd_target(id, szTarget, CMDTARGET_ALLOW_SELF);
    if (!iTarget || is_user_hltv(iTarget)) return PLUGIN_HANDLED;

    new szSavedSteam[36], iSavedSess;
    copy(szSavedSteam, charsmax(szSavedSteam), g_szSteamId[iTarget]);
    iSavedSess = g_pData[iTarget][PD_SESSION_ID];

    ResetPlayerSlot(iTarget);
    copy(g_szSteamId[iTarget], charsmax(g_szSteamId[]), szSavedSteam);
    g_pData[iTarget][PD_SESSION_ID] = iSavedSess;
    g_bLoaded[iTarget] = true;
    SavePlayerFull(iTarget);

    console_print(id, "[BioZE] РџСЂРѕС„РёР»СЊ РёРіСЂРѕРєР° %n СЃР±СЂРѕС€РµРЅ.", iTarget);
    return PLUGIN_HANDLED;
}

public Cmd_AdminStatus(const id, const iLevel, const iCid) {
    if (!cmd_access(id, iLevel, iCid, 1)) return PLUGIN_HANDLED;
    console_print(id, "[BioZE] Р Р°СѓРЅРґ #%d | РЎРѕСЃС‚РѕСЏРЅРёРµ: %d | SQL: %s | Р—РѕРЅР° СЌРІР°РєСѓР°С†РёРё РЅР°Р№РґРµРЅР°: %s",
        g_iRoundId, g_iRoundState, g_bSqlReady ? "OK" : "ERR", g_bEscapeZoneDetected ? "Р”Рђ" : "РќР•Рў");
    return PLUGIN_HANDLED;
}

// ================= SQLITE, РњРР“Р РђР¦РР Р РЎРћРҐР РђРќР•РќРР• =================
InitSQLite() {
    if (g_bSqlInitStarted) return;
    g_bSqlInitStarted = true;
    g_bSqlReady = false;

    SQL_SetAffinity("sqlite");

    new szDbName[64], szBaseDir[128], szFullDb[256];
    get_pcvar_string(g_pDbName, szDbName, charsmax(szDbName));
    if (!szDbName[0]) copy(szDbName, charsmax(szDbName), "bioze_rpg.sq3");

    get_datadir(szBaseDir, charsmax(szBaseDir));
    formatex(szFullDb, charsmax(szFullDb), "%s/sqlite/%s", szBaseDir, szDbName);

    g_hSqlTuple = SQL_MakeDbTuple("", "", "", szFullDb);
    if (g_hSqlTuple == Empty_Handle) {
        LogEvent("РљР РРўРР§Р•РЎРљРђРЇ РћРЁРР‘РљРђ: РЅРµ СѓРґР°Р»РѕСЃСЊ СЃРѕР·РґР°С‚СЊ SQLite tuple (%s).", szFullDb);
        return;
    }

    SQL_ThreadQuery(g_hSqlTuple, "Query_CreatePlayersTable",
        "CREATE TABLE IF NOT EXISTS bioze_players ("
        "steamid VARCHAR(36) PRIMARY KEY, "
        "name VARCHAR(32) NOT NULL, "
        "xp INTEGER DEFAULT 0, "
        "level INTEGER DEFAULT 1, "
        "prestige INTEGER DEFAULT 0, "
        "coins INTEGER DEFAULT 0, "
        "escapes INTEGER DEFAULT 0, "
        "infections INTEGER DEFAULT 0, "
        "kills INTEGER DEFAULT 0, "
        "rounds INTEGER DEFAULT 0, "
        "zclass INTEGER DEFAULT 2, "
        "armor_hp INTEGER DEFAULT 0, "
        "has_nvg INTEGER DEFAULT 0, "
        "nvg_on INTEGER DEFAULT 0, "
        "medkits INTEGER DEFAULT 0, "
        "xp_boost_items INTEGER DEFAULT 0, "
        "xp_boost_active INTEGER DEFAULT 0, "
        "xp_boost_uses INTEGER DEFAULT 0, "
        "vip_type INTEGER DEFAULT 0, "
        "vip_expires INTEGER DEFAULT 0, "
        "q_day_key VARCHAR(16) DEFAULT '', "
        "q_week_key VARCHAR(16) DEFAULT '', "
        "created_at INTEGER DEFAULT 0, "
        "last_seen INTEGER DEFAULT 0);"
    );
}

public Query_CreatePlayersTable(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° СЃРѕР·РґР°РЅРёСЏ bioze_players: %s", szError);
        return;
    }

    SQL_ThreadQuery(g_hSqlTuple, "Query_CreateTransactionsTable",
        "CREATE TABLE IF NOT EXISTS bioze_transactions ("
        "id INTEGER PRIMARY KEY AUTOINCREMENT, "
        "steamid VARCHAR(36) NOT NULL, "
        "op_type VARCHAR(24) NOT NULL, "
        "delta_coins INTEGER NOT NULL, "
        "coins_before INTEGER NOT NULL, "
        "coins_after INTEGER NOT NULL, "
        "reason VARCHAR(128) NOT NULL, "
        "actor VARCHAR(64) NOT NULL, "
        "created_at INTEGER NOT NULL);"
    );
}

public Query_CreateTransactionsTable(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° СЃРѕР·РґР°РЅРёСЏ bioze_transactions: %s", szError);
        return;
    }

    SQL_ThreadQuery(g_hSqlTuple, "Query_CreateAchievementsTable",
        "CREATE TABLE IF NOT EXISTS bioze_achievements ("
        "steamid VARCHAR(36) NOT NULL, "
        "ach_id INTEGER NOT NULL, "
        "progress INTEGER DEFAULT 0, "
        "done INTEGER DEFAULT 0, "
        "PRIMARY KEY (steamid, ach_id));"
    );
}

public Query_CreateAchievementsTable(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° СЃРѕР·РґР°РЅРёСЏ bioze_achievements: %s", szError);
        return;
    }

    SQL_ThreadQuery(g_hSqlTuple, "Query_CreateQuestsTable",
        "CREATE TABLE IF NOT EXISTS bioze_quests ("
        "steamid VARCHAR(36) NOT NULL, "
        "quest_id INTEGER NOT NULL, "
        "progress INTEGER DEFAULT 0, "
        "done INTEGER DEFAULT 0, "
        "PRIMARY KEY (steamid, quest_id));"
    );
}

public Query_CreateQuestsTable(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° СЃРѕР·РґР°РЅРёСЏ bioze_quests: %s", szError);
        return;
    }

    SQL_ThreadQuery(g_hSqlTuple, "Query_InitSchema",
        "CREATE TABLE IF NOT EXISTS bioze_schema ("
        "id INTEGER PRIMARY KEY CHECK (id = 1), "
        "version INTEGER NOT NULL);"
    );
}

public Query_InitSchema(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° СЃС…РµРјС‹ SQLite: %s", szError);
        return;
    }

    new szQuery[192];
    formatex(szQuery, charsmax(szQuery),
        "INSERT OR IGNORE INTO bioze_schema (id, version) VALUES (1, %d);", DB_SCHEMA_VERSION);
    SQL_ThreadQuery(g_hSqlTuple, "Query_MarkSqlReady", szQuery);
}

public Query_MarkSqlReady(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("РћС€РёР±РєР° Р·Р°РїРёСЃРё РІРµСЂСЃРёРё СЃС…РµРјС‹ SQLite: %s", szError);
        return;
    }

    g_bSqlReady = true;
    LogEvent("SQLite РіРѕС‚РѕРІР° (СЃС…РµРјР° v%d).", DB_SCHEMA_VERSION);
}

LoadPlayerFromDb(const id) {
    if (!g_bSqlReady || is_user_hltv(id)) return;
    if (!g_szSteamId[id][0]) {
        g_bLoaded[id] = true;
        return;
    }

    new iData[2];
    iData[0] = id;
    iData[1] = g_pData[id][PD_SESSION_ID];

    new szQuery[384];
    formatex(szQuery, charsmax(szQuery),
        "SELECT xp, level, prestige, coins, escapes, infections, kills, rounds, zclass, "
        "armor_hp, has_nvg, nvg_on, medkits, xp_boost_items, xp_boost_active, xp_boost_uses, "
        "vip_type, vip_expires, q_day_key, q_week_key "
        "FROM bioze_players WHERE steamid = '%s';", g_szSteamId[id]);
    SQL_ThreadQuery(g_hSqlTuple, "Query_LoadPlayer", szQuery, iData, sizeof(iData));

    formatex(szQuery, charsmax(szQuery),
        "SELECT ach_id, progress, done FROM bioze_achievements WHERE steamid = '%s';", g_szSteamId[id]);
    SQL_ThreadQuery(g_hSqlTuple, "Query_LoadAch", szQuery, iData, sizeof(iData));

    formatex(szQuery, charsmax(szQuery),
        "SELECT quest_id, progress, done FROM bioze_quests WHERE steamid = '%s';", g_szSteamId[id]);
    SQL_ThreadQuery(g_hSqlTuple, "Query_LoadQuests", szQuery, iData, sizeof(iData));
}

public Query_LoadPlayer(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    new id = iData[0];
    if (!is_user_connected(id) || is_user_hltv(id) || g_pData[id][PD_SESSION_ID] != iData[1]) return;

    if (iFailState == TQUERY_SUCCESS && SQL_NumResults(hQuery) > 0) {
        g_pData[id][PD_XP]              = max(0, SQL_ReadResult(hQuery, 0));
        g_pData[id][PD_LEVEL]           = clamp(SQL_ReadResult(hQuery, 1), 1, 50);
        g_pData[id][PD_PRESTIGE]        = clamp(SQL_ReadResult(hQuery, 2), 0, 10);
        g_pData[id][PD_COINS]           = max(0, SQL_ReadResult(hQuery, 3));
        g_pData[id][PD_ESCAPES]         = max(0, SQL_ReadResult(hQuery, 4));
        g_pData[id][PD_INFECTIONS]      = max(0, SQL_ReadResult(hQuery, 5));
        g_pData[id][PD_KILLS]           = max(0, SQL_ReadResult(hQuery, 6));
        g_pData[id][PD_ROUNDS]          = max(0, SQL_ReadResult(hQuery, 7));
        g_pData[id][PD_ZCLASS]          = clamp(SQL_ReadResult(hQuery, 8), 0, ZombieClassId - 1);
        g_pData[id][PD_ARMOR_HP]        = max(0, SQL_ReadResult(hQuery, 9));
        g_pData[id][PD_HAS_NVG]         = max(0, SQL_ReadResult(hQuery, 10));
        g_pData[id][PD_NVG_ON]          = max(0, SQL_ReadResult(hQuery, 11));
        g_pData[id][PD_MEDKITS]         = max(0, SQL_ReadResult(hQuery, 12));
        g_pData[id][PD_XP_BOOST_ITEMS]  = max(0, SQL_ReadResult(hQuery, 13));
        g_pData[id][PD_XP_BOOST_ACTIVE] = max(0, SQL_ReadResult(hQuery, 14));
        g_pData[id][PD_XP_BOOST_USES]   = max(0, SQL_ReadResult(hQuery, 15));
        g_pData[id][PD_VIP_TYPE]        = clamp(SQL_ReadResult(hQuery, 16), 0, 3);
        g_pData[id][PD_VIP_EXPIRES]     = SQL_ReadResult(hQuery, 17);
        SQL_ReadResult(hQuery, 18, g_szQuestDayKey[id], charsmax(g_szQuestDayKey[]));
        SQL_ReadResult(hQuery, 19, g_szQuestWeekKey[id], charsmax(g_szQuestWeekKey[]));
        IsPlayerVip(id);
    }

    EnsureQuestsFresh(id);
    g_pData[id][PD_DIRTY] = 0;
    g_bLoaded[id] = true;
}

public Query_LoadAch(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    new id = iData[0];
    if (!is_user_connected(id) || is_user_hltv(id) || g_pData[id][PD_SESSION_ID] != iData[1]) return;
    if (iFailState != TQUERY_SUCCESS) return;

    while (SQL_MoreResults(hQuery)) {
        new a = SQL_ReadResult(hQuery, 0);
        if (a >= 0 && a < MAX_ACH_COUNT) {
            g_iAchProgress[id][a] = SQL_ReadResult(hQuery, 1);
            g_iAchDone[id][a] = SQL_ReadResult(hQuery, 2);
        }
        SQL_NextRow(hQuery);
    }
}

public Query_LoadQuests(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    new id = iData[0];
    if (!is_user_connected(id) || is_user_hltv(id) || g_pData[id][PD_SESSION_ID] != iData[1]) return;
    if (iFailState != TQUERY_SUCCESS) return;

    EnsureQuestsFresh(id);
    while (SQL_MoreResults(hQuery)) {
        new q = SQL_ReadResult(hQuery, 0);
        if (q >= 0 && q < MAX_QUEST_COUNT) {
            g_iQuestProgress[id][q] = SQL_ReadResult(hQuery, 1);
            g_iQuestDone[id][q] = SQL_ReadResult(hQuery, 2);
        }
        SQL_NextRow(hQuery);
    }
}

SavePlayerFull(const id) {
    if (!g_bSqlReady || !g_szSteamId[id][0] || !g_bLoaded[id] || IsPlayerExcluded(id)) return;

    new szName[MAX_NAME_LENGTH * 2];
    get_user_name(id, szName, charsmax(szName));
    SQL_QuoteString(Empty_Handle, szName, charsmax(szName), szName);

    new iNow = get_systime();
    new szQuery[1024];
    formatex(szQuery, charsmax(szQuery),
        "INSERT OR REPLACE INTO bioze_players ("
        "steamid, name, xp, level, prestige, coins, escapes, infections, kills, rounds, "
        "zclass, armor_hp, has_nvg, nvg_on, medkits, xp_boost_items, xp_boost_active, xp_boost_uses, "
        "vip_type, vip_expires, q_day_key, q_week_key, created_at, last_seen) VALUES ("
        "'%s', '%s', %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, %d, '%s', '%s', %d, %d);",
        g_szSteamId[id], szName, g_pData[id][PD_XP], g_pData[id][PD_LEVEL], g_pData[id][PD_PRESTIGE],
        max(0, g_pData[id][PD_COINS]), g_pData[id][PD_ESCAPES], g_pData[id][PD_INFECTIONS],
        g_pData[id][PD_KILLS], g_pData[id][PD_ROUNDS], g_pData[id][PD_ZCLASS], g_pData[id][PD_ARMOR_HP],
        g_pData[id][PD_HAS_NVG], g_pData[id][PD_NVG_ON], g_pData[id][PD_MEDKITS],
        g_pData[id][PD_XP_BOOST_ITEMS], g_pData[id][PD_XP_BOOST_ACTIVE], g_pData[id][PD_XP_BOOST_USES],
        g_pData[id][PD_VIP_TYPE], g_pData[id][PD_VIP_EXPIRES], g_szQuestDayKey[id], g_szQuestWeekKey[id],
        iNow, iNow);
    SQL_ThreadQuery(g_hSqlTuple, "Query_Ignore", szQuery);

    for (new a = 0; a < MAX_ACH_COUNT; a++) {
        formatex(szQuery, charsmax(szQuery),
            "INSERT OR REPLACE INTO bioze_achievements (steamid, ach_id, progress, done) VALUES ('%s', %d, %d, %d);",
            g_szSteamId[id], a, g_iAchProgress[id][a], g_iAchDone[id][a]);
        SQL_ThreadQuery(g_hSqlTuple, "Query_Ignore", szQuery);
    }

    for (new q = 0; q < MAX_QUEST_COUNT; q++) {
        formatex(szQuery, charsmax(szQuery),
            "INSERT OR REPLACE INTO bioze_quests (steamid, quest_id, progress, done) VALUES ('%s', %d, %d, %d);",
            g_szSteamId[id], q, g_iQuestProgress[id][q], g_iQuestDone[id][q]);
        SQL_ThreadQuery(g_hSqlTuple, "Query_Ignore", szQuery);
    }

    g_pData[id][PD_DIRTY] = 0;
}

public Task_Autosave() {
    remove_task(TASK_AUTOSAVE);
    new Float:flSaveInt = floatmax(30.0, get_pcvar_float(g_pAutosaveInt));
    set_task(flSaveInt, "Task_Autosave", TASK_AUTOSAVE, .flags = "b");

    for (new i = 1; i <= MaxClients; i++) {
        if (is_user_connected(i) && !is_user_hltv(i) && g_bLoaded[i] && g_pData[i][PD_DIRTY]) {
            SavePlayerFull(i);
        }
    }
}

public Query_Ignore(iFailState, Handle:hQuery, szError[], iError, iData[], iSize, Float:flQueueTime) {
    if (iFailState != TQUERY_SUCCESS) {
        LogEvent("SQL РѕС€РёР±РєР°: %s", szError);
    }
}