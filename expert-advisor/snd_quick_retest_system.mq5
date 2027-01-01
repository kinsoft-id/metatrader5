//+------------------------------------------------------------------+
//|                                             SND_Quick_Retest_System.mq5|
//|                                  Copyright 2026, User            |
//+------------------------------------------------------------------+
#property strict
#include <Trade\Trade.mqh> 

//--- Input Parameters
input double InpBasingRatio    = 0.50; // Rasio maksimal body candle untuk Base
input double InpImpulsiveRatio = 0.55; // Rasio minimal body candle untuk Leg In/Out
input int    InpMaxBase     = 6;    // Maksimal candle base berurutan
input bool   InpShowRBR     = true;  // Tampilkan Rally Base Rally
input bool   InpShowDBD     = true;  // Tampilkan Drop Base Drop
input bool   InpShowDBR     = false;  // Tampilkan Drop Base Rally
input bool   InpShowRBD     = false;  // Tampilkan Rally Base Drop
input int InpMaxZones = 10; // Maksimal zona yang ditampilkan
enum ENUM_EMA_FILTER_MODE
{
   EMAFILTER_OFF  = 0, // Off
   EMAFILTER_ON   = 1, // On
   EMAFILTER_AUTO = 2  // Auto Limit Saja
};
enum ENUM_FILTER_MA_TYPE
{
   FILTERMA_SMA = 0, // SMA
   FILTERMA_EMA = 1  // EMA
};
input ENUM_EMA_FILTER_MODE InpEmaFilterMode = EMAFILTER_ON; // Filter MA cepat vs MA lambat
input ENUM_FILTER_MA_TYPE  InpMaFastType = FILTERMA_SMA;    // Tipe MA cepat
input int                  InpMaFast     = 4;               // Periode MA cepat
input ENUM_FILTER_MA_TYPE  InpMaSlowType = FILTERMA_SMA;    // Tipe MA lambat
input int                  InpMaSlow     = 5;               // Periode MA lambat

input group "--- BATAS RANGE ORDER (Buy/Sell Order & Now) ---"
input double InpMinRangePips = 20.0; // Range minimal Floor-Ceiling (pips, 0 = OFF)
input double InpMaxRangePips = 40.0; // Range maksimal Floor-Ceiling (pips, 0 = OFF)
input double InpPipSize      = 0.0;  // Nilai harga 1 pip (0 = otomatis)

enum ENUM_LOT_MODE
{
   LOT_MANUAL    = 0, // Lot manual
   LOT_AUTO_RISK = 1  // Auto lot dari risk %
};

input group "--- RISK & TRANSMISSION ---"
input ENUM_LOT_MODE InpLotMode     = LOT_AUTO_RISK; // Mode lot
input double        InpRiskPerSetup = 1.0;      // Risk % per setup (bukan per trade)
input double        InpSplitLot1    = 50.0;      // Split S&D order 1 %
input double        InpSplitLot2    = 30.0;      // Split S&D order 2 %
input double        InpSplitLot3    = 20.0;      // Split S&D order 3 %
const int           InpMaxTradesPerDay = 50;     // Max trades per hari (dari history) — tidak bisa diubah di input
const int           InpMaxOpenSimultaneous = 2;  // Max posisi/order terbuka bersamaan — tidak bisa diubah di input
input bool          InpHardDailyStop = false;     // Hard Daily Stop (close semua + disable)
input double        InpMaxDailyLossPercent = 2.0; // Hard stop jika Daily PnL+floating <= -%
input int           InpPendingExpireMinutes = 60; // Cancel pending jika tidak kejemput (menit)
input bool          InpCutLossSma5 = false;       // Cutloss close candle: body break SMA 5
input int           InpLossStreakLimit = 2;      // Jumlah loss berurutan pemicu jeda (0 = OFF)
input int           InpLossCooldownMinutes = 5; // Lama jeda setelah loss berurutan (menit)
input int           InpLossGroupSeconds = 5;     // Close dalam X detik = 1 hasil (0 = per posisi)
input ulong InpMagicNumber = 1111; // Magic Number (Harus beda tiap chart)
input group "--- TAMPILAN DASHBOARD ---"
input int InpHeaderY  = 6;   // Posisi header dari atas (kecilkan jika kepotong)
input int InpFieldGap = 25;  // Jarak baris Floor-Risk
input int InpBtnH     = 26;  // Tinggi tombol


enum ENUM_TP_MODE
{
   TPMODE_DEFAULT = 0, // TP bertingkat (TP1, TP2, TP3)
   TPMODE_TP2     = 1, // Semua order TP2
   TPMODE_TP3     = 2  // Semua order TP3
};

enum ENUM_CUT_MODE
{
   CUT_OFF = 0,
   CUT_SND,
   CUT_EMA20,
   CUT_EMA50,
   CUT_EMA100,
   CUT_EMA200,
   CUT_TP05,
   CUT_TP1,
   CUT_TP2,
   CUT_TP3
};

enum ENUM_CUTLOSS_MODE
{
   CUTLOSS_OFF = 0,
   CUTLOSS_SMA5,    // body break SMA 5
   CUTLOSS_BBMID,   // body break middle BB
   CUTLOSS_BBOUTER  // sell: body break upper BB, buy: body break lower BB
};

#define BLOCK_WARNING "INI ANGKA CUKUP DAN BATASAN SAYA!\nSABAR DAN IKHLASKAN"

CTrade trade;
ENUM_TP_MODE  g_tpMode = TPMODE_TP2;
ENUM_CUT_MODE g_cutMode = CUT_OFF;
ENUM_CUTLOSS_MODE g_cutLossMode = CUTLOSS_OFF;
const int g_cutPeriods[4] = {20, 50, 100, 200};
int      g_cutEmaHandle[4] = {INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE, INVALID_HANDLE};
double   g_cutPrevDiff = 0.0;
ulong    g_cutModeChangedMs = 0;
#define CUT_TP_DELAY_MS 2000 // waktu untuk lewat mode TP saat memilih dengan [C]
datetime g_alertedCooldownUntil = 0;
string   g_blockReason = "";
datetime g_blockShowUntil = 0;
int g_emaFastHandle = INVALID_HANDLE;
int g_emaSlowHandle = INVALID_HANDLE;
int g_sma5Handle = INVALID_HANDLE;
int g_sma20Handle = INVALID_HANDLE;
int g_ema9Handle = INVALID_HANDLE;
int g_bbHandle = INVALID_HANDLE;
// Di bagian atas (ubah variabel global menjadi tanpa nilai instan dahulu)
string PREF;
string ZONE_PREF;

bool IsDashboardVisible = true;
bool IsQuoteVisible = false;
bool IsSDScanning = false;
bool IsAutoRBR = false;
bool IsAutoDBD = false;
bool IsAutoDBR = false;
bool IsAutoRBD = false;
bool IsSma35 = false;
bool IsEma9 = false;
bool IsEma50 = false;
bool IsEma100 = false;
bool IsBbBuy = false;
bool IsBbSell = false;
bool IsBbLoBuy = false;
bool IsBbHiSell = false;
datetime g_lastSma35Bar = 0;
datetime g_lastEma9Bar = 0;
datetime g_lastEma50Bar = 0;
datetime g_lastEma100Bar = 0;
datetime g_lastAutoZoneBar = 0;
datetime g_lastAutoRevBar = 0;
bool IsAutoLot = true;
double g_lastManualLot = 0.01;
double g_lastRiskPct = 0.12;
int UI_Y = 100;
int HEADER_Y = 50;
int PANEL_W = 520;
int PANEL_H = 740;
int UI_OFFSCREEN = -2000;
int g_hdrH = 32;
int g_btnH = 26;
int g_fieldGap = 25;
int g_editH = 22;
int g_yLayers = 0;
int g_yLot = 0;
int g_yDraw = 0;
int g_yFields = 0;
int g_yBuy = 0;
int g_yDel = 0;
int g_yCloseP = 0;
int g_yCloseO = 0;
int g_yNow = 0;
int g_yAuto1 = 0;
int g_yAuto2 = 0;
int g_yReset = 0; 
int g_yMode = 0;
int g_yCutLoss = 0;
int g_ySma35 = 0;
int g_yBb = 0;
int g_yBbOuter = 0;
int g_yEmaLevel = 0;

// --- Function Declarations ---
void InitLayout();
void CreateDashboard();
void CreateDrawingLines();
void CalculateAndDrawAll();
void ScanSD();
bool IsImpulsive(int index);
bool IsBasing(int index);
void UpdateLine(string name, double price, color clr);
void UpdateInput(string name, double price);
double GetInputValue(string name);
void PlaceBuyOrder();
void PlaceSellOrder();
void PlaceBuyNow();
void PlaceSellNow();
bool DrawingLinesActive();
bool PriceInDrawArea(double price);
double GetDrawnLinePrice(string name);
void TryAutoLimitFromZone(const string type, const double baseLow, const double baseHigh);
int  GetInitialY(string name);
void CreateObject(string name, ENUM_OBJECT type, int win, int x, int y, int w, int h, color clr);
void CreateLabel(string name, int x, int y, string text, color clr);
void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr);
void CreateEdit(string name, int x, int y, int w, int h, string val);
void DelPO(ENUM_ORDER_TYPE type);
void CloseAllPositions();
void CloseAllOrders();
void ApplyQuoteVisibility();
void DrawNativeLabel(string name, string text, int x, int y, color clr);
void UpdateLiveClock();
void DrawCandleCountdown(const string text, const datetime barTime, const int periodSec, const color clr);
double PipSize();
bool RangeAllowsEntry(string &reason);
void ApplyLotModeUI();
void CreateCalcLotLabel();
void UpdateLotRiskDisplay(double bEntry, double bSL, double sEntry, double sSL);
double CalcRiskUSD(ENUM_ORDER_TYPE orderType, double entry, double sl, double lot, int layers);
double NormalizeLot(double lot);
double GetRiskBaseAmount();
int    GetLayerCount();
double GetSplitWeight(int layerIndex, int layerCount);
double CalcLotPerSetup(ENUM_ORDER_TYPE orderType, double entry, double sl, double riskPct);
double GetResolvedLot(ENUM_ORDER_TYPE orderType, double entry, double sl);
double GetLayerLot(ENUM_ORDER_TYPE orderType, double entry, double sl, int layerIndex);
string FormatLayerLots(ENUM_ORDER_TYPE orderType, double entry, double sl);
double CalcSetupRiskUSD(ENUM_ORDER_TYPE orderType, double entry, double sl);
int    TodayKey();
datetime ServerNow();
datetime DayStartTime();
string GVDayName();
string GVStartEqName();
void   EnsureDayState();
int    CountPositionsOpenedToday();
int    CountOpenSimultaneous();
bool   WouldExceedDailyPositionLimit(const int extraPositions, string &reason);
double GetEADailyPnL();
double GetAccountDailyPnL();
double GetDailyPnLPercent();
datetime DayStartTime();
string GVHaltName();
bool   IsHardStopActive();
void   FlattenAccount();
void   TriggerHardDailyStop(const double pnlPct);
void   CheckHardDailyStop();
void   ManagePendingOrders();
bool   IsBuyPendingType(const long type);
bool   IsSellPendingType(const long type);
datetime LossCooldownUntil();
bool   IsLossCooldownActive(string &reason);
void   CheckLossCooldown();
void   NotifyBlocked(const string action, const string reason);
void   UpdateBlockLabel();
int    TpIndexForLayer(const int layerIndex);
void   ApplyTpModeUI();
void   ActionToggleTpMode();
void   ApplyCutProfitUI();
void   ActionToggleCutProfit();
double FindOppositeCutPrice(const bool isBuy, const double fromPrice, const double tpLimit);
double ClipTpToOppositeZone(const bool isBuy, const double entry, const double tp);
void   ManageOppositeZoneCutProfit();
void   ManageEmaCutProfit();
void   ManageTpCutProfit();
void   ManageCutLossSma5();
void   ApplyCutLossUI();
void   ActionToggleCutLoss();
void   CloseOnBodyBreak(const double level, const bool buyBreakDown, const bool sellBreakUp, const string label);
void   ManageSma35Entry();
void   ManageMaLevelPending(const bool enabled, const int entryH, const int slH,
                            const string buyCmt, const string sellCmt, const string label, const string slName,
                            datetime &skipBar);
void   PlaceOrUpdateMaPending(const bool isBuy, const double entry, const double sl, const double tp, const double minDist, const string cmt);
void   ApplySma35UI();
void   ActionToggleSma35();
void   ActionToggleEma9();
void   ApplyEmaLevelUI();
void   ActionToggleEma50();
void   ActionToggleEma100();
void   ApplyBbBandUI();
void   ActionToggleBbBuy();
void   ActionToggleBbSell();
void   ActionToggleBbLoBuy();
void   ActionToggleBbHiSell();
void   DeleteBbPendings(const bool isBuy);
void   DeleteBbPendingsTag(const string tag);
ulong  FindBbPending(const bool isBuy);
ulong  FindBbPendingTag(const string tag);
bool   HasBbPosition(const bool isBuy);
bool   HasBbPositionTag(const string tag, const bool isBuy);
void   ManageBbBandOrders();
void   ManageOneBbOuter(const bool isBuy);
void   UpdateHardStopLabel();
bool   IsTradingBlocked(string &reason, const int extraPositions = 0);
void   ActionDrawLine();
void   ActionScanSD();
void   ActionBuyOrder();
void   ActionSellOrder();
void   ActionDelBuy();
void   ActionDelSell();
void   ActionClosePositions();
void   ActionCloseOrders();
void   ActionToggleAuto(const int which);
void   ActionToggleDashboard();
void   ActionToggleQuote();
void   ActionReset();
void   ApplyAutoTypeUI(const string btn, const bool on, const string typeName, const string key);
void   ApplyAllAutoUI();
bool   AutoEnabledForType(const string type);
ENUM_MA_METHOD FilterMaMethod(const ENUM_FILTER_MA_TYPE type);
string FilterMaName(const ENUM_FILTER_MA_TYPE type, const int period);
bool   EmaFilterAllows(const string type, string &reason);
bool   EmaFilterAllowsEntry(const bool isBuy, string &reason);
bool   HotkeyModifiersFree();
void   HandleHotkey(const long key);

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit() 
{ 
   // Membuat nama objek unik, contoh hasil: "SND_55555_"
   PREF = "SNDQR_" + IntegerToString(InpMagicNumber) + "_";
   ZONE_PREF = "SNDQR_Z_" + IntegerToString(InpMagicNumber) + "_";
   InitLayout();

   IsAutoLot = (InpLotMode == LOT_AUTO_RISK);
   g_lastRiskPct = (InpRiskPerSetup > 0.0) ? InpRiskPerSetup : 0.12;
   g_cutLossMode = InpCutLossSma5 ? CUTLOSS_SMA5 : CUTLOSS_OFF;
   EnsureDayState();
   
   // Mengatur agar setiap kali EA ini mengirim order, Magic Number langsung terpasang otomatis
   trade.SetExpertMagicNumber(InpMagicNumber);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrWhite);
   ChartSetInteger(0, CHART_COLOR_FOREGROUND, clrBlack);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BULL, clrWhite);
   ChartSetInteger(0, CHART_COLOR_CANDLE_BEAR, clrBlack);
   if(InpMinRangePips > 0.0 && InpMaxRangePips > 0.0 && InpMinRangePips > InpMaxRangePips)
   {
      Alert("Range minimal tidak boleh lebih besar dari range maksimal.");
      return INIT_PARAMETERS_INCORRECT;
   }
   ChartSetInteger(0, CHART_SHIFT, true); // ruang kosong di kanan untuk countdown
   g_emaFastHandle = iMA(_Symbol, PERIOD_CURRENT, InpMaFast, 0, FilterMaMethod(InpMaFastType), PRICE_CLOSE);
   g_emaSlowHandle = iMA(_Symbol, PERIOD_CURRENT, InpMaSlow, 0, FilterMaMethod(InpMaSlowType), PRICE_CLOSE);
   if(g_emaFastHandle == INVALID_HANDLE || g_emaSlowHandle == INVALID_HANDLE)
   {
      Print("Gagal membuat handle ", FilterMaName(InpMaFastType, InpMaFast), " / ", FilterMaName(InpMaSlowType, InpMaSlow));
      return INIT_FAILED;
   }

   for(int i = 0; i < 4; i++)
   {
      g_cutEmaHandle[i] = iMA(_Symbol, PERIOD_CURRENT, g_cutPeriods[i], 0, MODE_EMA, PRICE_CLOSE);
      if(g_cutEmaHandle[i] == INVALID_HANDLE)
      {
         Print("Gagal membuat handle EMA ", g_cutPeriods[i]);
         return INIT_FAILED;
      }
   }
   g_sma5Handle = iMA(_Symbol, PERIOD_CURRENT, 5, 0, MODE_SMA, PRICE_CLOSE);
   g_sma20Handle = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);
   g_ema9Handle = iMA(_Symbol, PERIOD_CURRENT, 9, 0, MODE_EMA, PRICE_CLOSE);
   g_bbHandle   = iBands(_Symbol, PERIOD_CURRENT, 20, 0, 2.0, PRICE_CLOSE);
   if(g_sma5Handle == INVALID_HANDLE)
   {
      Print("Gagal membuat handle SMA 5");
      return INIT_FAILED;
   }
   if(g_sma20Handle == INVALID_HANDLE)
   {
      Print("Gagal membuat handle SMA 20");
      return INIT_FAILED;
   }
   if(g_ema9Handle == INVALID_HANDLE)
   {
      Print("Gagal membuat handle EMA 9");
      return INIT_FAILED;
   }
   if(g_bbHandle == INVALID_HANDLE)
   {
      Print("Gagal membuat handle Bollinger Bands");
      return INIT_FAILED;
   }
   g_cutPrevDiff = 0.0; // global bertahan saat ganti timeframe, jadi direset di sini

   CreateDashboard(); 
   CheckHardDailyStop(); 

   // --- KUNCI: Aktifkan timer 1 detik untuk detak jam ---
   // --- WAJIB DI PALING BAWAH SEBELUM RETURN ---
   ResetLastError();
   if(!EventSetTimer(1))
   {
      Print("Gagal mengaktifkan Timer! Error Code: ", GetLastError());
   }
    
   return(INIT_SUCCEEDED); 
}

void OnDeinit(const int reason) 
{ 
   EventKillTimer();
   if(g_emaFastHandle != INVALID_HANDLE) IndicatorRelease(g_emaFastHandle);
   if(g_emaSlowHandle != INVALID_HANDLE) IndicatorRelease(g_emaSlowHandle);
   if(g_sma5Handle != INVALID_HANDLE) IndicatorRelease(g_sma5Handle);
   if(g_sma20Handle != INVALID_HANDLE) IndicatorRelease(g_sma20Handle);
   if(g_ema9Handle != INVALID_HANDLE) IndicatorRelease(g_ema9Handle);
   if(g_bbHandle != INVALID_HANDLE) IndicatorRelease(g_bbHandle);
   for(int i = 0; i < 4; i++)
      if(g_cutEmaHandle[i] != INVALID_HANDLE) IndicatorRelease(g_cutEmaHandle[i]);
   ObjectsDeleteAll(0, PREF); 
   ObjectsDeleteAll(0, ZONE_PREF); 
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrWhite);
}

void OnTick() { 
   CheckHardDailyStop();
   ManagePendingOrders();
   ManageOppositeZoneCutProfit();
   ManageEmaCutProfit();
   ManageTpCutProfit();
   CheckLossCooldown();
   ManageSma35Entry();
   ManageMaLevelPending(IsEma9,   g_ema9Handle,      g_sma20Handle,     "EMA9 Buy",   "EMA9 Sell",   "EMA 9",   "SMA 20",  g_lastEma9Bar);
   ManageMaLevelPending(IsEma50,  g_cutEmaHandle[1], g_cutEmaHandle[2], "EMA50 Buy",  "EMA50 Sell",  "EMA 50",  "EMA 100", g_lastEma50Bar);
   ManageMaLevelPending(IsEma100, g_cutEmaHandle[2], g_cutEmaHandle[3], "EMA100 Buy", "EMA100 Sell", "EMA 100", "EMA 200", g_lastEma100Bar);
   ManageBbBandOrders();
   UpdateLiveClock();
   ApplyQuoteVisibility();

   static datetime lastBarTime = 0;
   datetime curBarTime = iTime(_Symbol, _Period, 0);
   if(curBarTime != lastBarTime) {
      lastBarTime = curBarTime;
      ManageCutLossSma5();
      if(IsSDScanning) ScanSD();
   }
}

// --- FUNGSI TIMER UNTUK MENYETEL WARNA MULTI EMA DARI EA ---
void OnTimer()
{
   static bool quotesDrawn = false;
   if(!quotesDrawn)
   {
      DrawNativeLabel(PREF + "Skor1", "Skor 1: PLN, Whitespace, Flip, Kiss/Quick Retest, Front Running", (PANEL_W + 20), 75, clrBlack);
      DrawNativeLabel(PREF + "Skor2", "Skor 2: SR (Sering Respon), Profit Zone, Fibo, Curve/PAC, PPZ", (PANEL_W + 20), 100, clrBlack);
      DrawNativeLabel(PREF + "Quote1", "Re-Entry di Area yang sama Maksimal 3x Pantulan", (PANEL_W + 20), 125, clrBlack);
      DrawNativeLabel(PREF + "Quote2", "Jam Trading: 08-16 WIB, 20-22 WIB", (PANEL_W + 20), 150, clrBlack);
      quotesDrawn = true;
      ApplyQuoteVisibility();
   }
   UpdateLiveClock();
   CheckHardDailyStop();
   ManagePendingOrders();
   ManageTpCutProfit();
   CheckLossCooldown();
   UpdateBlockLabel();
   ChartRedraw();
}

void UpdateLiveClock()
{
   datetime wib = TimeGMT() + 7 * 3600;
   string wibClock = TimeToString(wib, TIME_MINUTES | TIME_SECONDS);

   datetime barTime = iTime(_Symbol, _Period, 0);
   int periodSec = PeriodSeconds(_Period);
   int remain = 0;
   if(barTime > 0 && periodSec > 0)
   {
      remain = (int)((barTime + periodSec) - TimeCurrent());
      if(remain < 0)
         remain = 0;
   }

   int hh = remain / 3600;
   int mm = (remain % 3600) / 60;
   int ss = remain % 60;
   string cd = (hh > 0)
      ? StringFormat("%d:%02d:%02d", hh, mm, ss)
      : StringFormat("%02d:%02d", mm, ss);

   color clr = (remain <= 10) ? clrOrangeRed : clrBlack;
   DrawNativeLabel(PREF + "Live_Clock", "WIB " + wibClock, (PANEL_W + 20), 50, clrBlack);
   DrawCandleCountdown(cd, barTime, periodSec, clr);
}

// Countdown menempel di kanan candle berjalan, mengikuti harga Bid
void DrawCandleCountdown(const string text, const datetime barTime, const int periodSec, const color clr)
{
   double price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(barTime <= 0 || periodSec <= 0 || price <= 0.0) return;

   string name = PREF + "Countdown";
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TEXT, 0, barTime + periodSec, price);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   }
   ObjectMove(0, name, 0, barTime + periodSec, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

void ActionDrawLine()
{
   CreateDrawingLines();
   CalculateAndDrawAll();
}

void ActionScanSD()
{
   IsSDScanning = !IsSDScanning;
   if(IsSDScanning)
   {
      ScanSD();
      ObjectSetString(0, PREF+"BtnScanSD", OBJPROP_TEXT, "S&D: ON [A]");
      ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_BGCOLOR, clrGreen);
   }
   else
   {
      ObjectsDeleteAll(0, ZONE_PREF);
      ObjectSetString(0, PREF+"BtnScanSD", OBJPROP_TEXT, "Scan S&D [A]");
      ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_BGCOLOR, clrDarkGreen);
   }
}

void ActionBuyOrder()     { PlaceBuyOrder(); }
void ActionSellOrder()    { PlaceSellOrder(); }
void ActionDelBuy()
{
   DelPO(ORDER_TYPE_BUY_LIMIT);
   DelPO(ORDER_TYPE_BUY_STOP);
}
void ApplyTpModeUI()
{
   if(ObjectFind(0, PREF+"BtnTpMode") < 0) return;
   string text;
   color bg;
   if(g_tpMode == TPMODE_TP2)      { text = "TP: TP2 Only [T]"; bg = clrDarkSlateBlue; }
   else if(g_tpMode == TPMODE_TP3) { text = "TP: TP3 Only [T]"; bg = clrIndigo; }
   else
   {
      int layers = GetLayerCount();
      text = (layers >= 3) ? "TP: TP1+TP2+TP3 [T]" : (layers == 2 ? "TP: TP1+TP2 [T]" : "TP: TP1 [T]");
      bg = clrTeal;
   }
   ObjectSetString(0, PREF+"BtnTpMode", OBJPROP_TEXT, text);
   ObjectSetInteger(0, PREF+"BtnTpMode", OBJPROP_BGCOLOR, bg);
}
void ActionToggleTpMode()
{
   if(g_tpMode == TPMODE_DEFAULT)  g_tpMode = TPMODE_TP2;
   else if(g_tpMode == TPMODE_TP2) g_tpMode = TPMODE_TP3;
   else                            g_tpMode = TPMODE_DEFAULT;
   ApplyTpModeUI();
}
void ApplyCutProfitUI()
{
   if(ObjectFind(0, PREF+"BtnCutProfit") < 0) return;
   string text = "Cut Profit: OFF [C]";
   color bg = clrGray;
   switch(g_cutMode)
   {
      case CUT_SND:    text = "Cut Profit: S&D [C]";     bg = clrSaddleBrown; break;
      case CUT_EMA20:  text = "Cut Profit: EMA 20 [C]";  bg = clrGreen;       break;
      case CUT_EMA50:  text = "Cut Profit: EMA 50 [C]";  bg = clrRed;         break;
      case CUT_EMA100: text = "Cut Profit: EMA 100 [C]"; bg = clrOrange;      break;
      case CUT_EMA200: text = "Cut Profit: EMA 200 [C]"; bg = clrBlack;       break;
      case CUT_TP05:   text = "Cut Profit: TP0.5 [C]";   bg = clrOlive;       break;
      case CUT_TP1:    text = "Cut Profit: TP1 [C]";     bg = clrTeal;        break;
      case CUT_TP2:    text = "Cut Profit: TP2 [C]";     bg = clrMediumBlue;  break;
      case CUT_TP3:    text = "Cut Profit: TP3 [C]";     bg = clrPurple;      break;
      default: break;
   }
   ObjectSetString(0, PREF+"BtnCutProfit", OBJPROP_TEXT, text);
   ObjectSetInteger(0, PREF+"BtnCutProfit", OBJPROP_BGCOLOR, bg);
}
// Urutan: OFF -> S&D -> EMA 20/50/100/200 -> TP0.5 -> TP1 -> TP2 -> TP3 -> OFF
void ActionToggleCutProfit()
{
   g_cutMode = (g_cutMode == CUT_TP3) ? CUT_OFF : (ENUM_CUT_MODE)(g_cutMode + 1);
   g_cutPrevDiff = 0.0;
   g_cutModeChangedMs = GetTickCount64();
   ApplyCutProfitUI();
   if(g_cutMode == CUT_SND && !IsSDScanning)
      Print("Cut Profit S&D butuh S&D [A] aktif.");
}
void ApplyCutLossUI()
{
   if(ObjectFind(0, PREF+"BtnCutLoss") < 0) return;
   string text = "CutLoss: OFF [L]";
   color bg = clrGray;
   switch(g_cutLossMode)
   {
      case CUTLOSS_SMA5:    text = "CutLoss: SMA 5 [L]";     bg = clrFireBrick; break;
      case CUTLOSS_BBMID:   text = "CutLoss: BB Mid [L]";    bg = clrMaroon; break;
      case CUTLOSS_BBOUTER: text = "CutLoss: BB Outer [L]";  bg = clrDarkRed; break;
      default: break;
   }
   ObjectSetString(0, PREF+"BtnCutLoss", OBJPROP_TEXT, text);
   ObjectSetInteger(0, PREF+"BtnCutLoss", OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, PREF+"BtnCutLoss", OBJPROP_COLOR, (g_cutLossMode == CUTLOSS_OFF) ? clrBlack : clrWhite);
}
void ActionToggleCutLoss()
{
   g_cutLossMode = (g_cutLossMode == CUTLOSS_BBOUTER) ? CUTLOSS_OFF : (ENUM_CUTLOSS_MODE)(g_cutLossMode + 1);
   ApplyCutLossUI();
   Print("Cut Loss: ",
         g_cutLossMode == CUTLOSS_SMA5 ? "SMA 5" :
         g_cutLossMode == CUTLOSS_BBMID ? "BB Middle" :
         g_cutLossMode == CUTLOSS_BBOUTER ? "BB Outer (sell upper / buy lower)" : "OFF");
}
void ActionDelSell()
{
   DelPO(ORDER_TYPE_SELL_LIMIT);
   DelPO(ORDER_TYPE_SELL_STOP);
}
void ActionClosePositions() { CloseAllPositions(); }
void ActionCloseOrders()    { CloseAllOrders(); }
bool AutoEnabledForType(const string type)
{
   if(type == "RBR") return IsAutoRBR;
   if(type == "DBD") return IsAutoDBD;
   if(type == "DBR") return IsAutoDBR;
   if(type == "RBD") return IsAutoRBD;
   return false;
}

ENUM_MA_METHOD FilterMaMethod(const ENUM_FILTER_MA_TYPE type)
{
   return (type == FILTERMA_EMA) ? MODE_EMA : MODE_SMA;
}

string FilterMaName(const ENUM_FILTER_MA_TYPE type, const int period)
{
   return (type == FILTERMA_EMA ? "EMA " : "SMA ") + IntegerToString(period);
}

bool EmaFilterAllows(const string type, string &reason)
{
   if(InpEmaFilterMode == EMAFILTER_OFF) return true;
   if(g_emaFastHandle == INVALID_HANDLE || g_emaSlowHandle == INVALID_HANDLE)
   {
      reason = "handle MA tidak valid";
      return false;
   }

   double fast[1], slow[1];
   if(CopyBuffer(g_emaFastHandle, 0, 0, 1, fast) < 1 || CopyBuffer(g_emaSlowHandle, 0, 0, 1, slow) < 1)
   {
      reason = "data MA belum siap";
      return false;
   }
   if(fast[0] == 0.0 || slow[0] == 0.0)
   {
      reason = "nilai MA kosong";
      return false;
   }

   bool bull = (fast[0] > slow[0]);
   bool bear = (fast[0] < slow[0]);
   bool demand = (type == "RBR" || type == "DBR");
   bool supply = (type == "DBD" || type == "RBD");

   if(demand && bull) return true;
   if(supply && bear) return true;

   string fastName = FilterMaName(InpMaFastType, InpMaFast);
   string slowName = FilterMaName(InpMaSlowType, InpMaSlow);
   if(!bull && !bear)
      reason = fastName + " sama dengan " + slowName;
   else
      reason = fastName + (bull ? " di atas " : " di bawah ") + slowName
             + " (hanya " + (bull ? "RBR/DBR" : "DBD/RBD") + ")";
   return false;
}
// Untuk entry manual (Buy/Sell Order dan Now): hanya berlaku di mode On
bool EmaFilterAllowsEntry(const bool isBuy, string &reason)
{
   if(InpEmaFilterMode != EMAFILTER_ON) return true;
   if(EmaFilterAllows(isBuy ? "RBR" : "DBD", reason)) return true;

   // Ganti keterangan tipe zona menjadi arah entry
   StringReplace(reason, "(hanya RBR/DBR)", "(hanya Buy)");
   StringReplace(reason, "(hanya DBD/RBD)", "(hanya Sell)");
   return false;
}
void ApplyAutoTypeUI(const string btn, const bool on, const string typeName, const string key)
{
   if(ObjectFind(0, PREF+btn) < 0) return;
   ObjectSetString(0, PREF+btn, OBJPROP_TEXT, typeName + (on ? ": ON [" : ": OFF [") + key + "]");
   ObjectSetInteger(0, PREF+btn, OBJPROP_BGCOLOR, on ? clrGreen : clrGray);
   ObjectSetInteger(0, PREF+btn, OBJPROP_COLOR, on ? clrWhite : clrBlack);
}
void ApplyAllAutoUI()
{
   ApplyAutoTypeUI("BtnAutoRBR", IsAutoRBR, "RBR", "1");
   ApplyAutoTypeUI("BtnAutoDBD", IsAutoDBD, "DBD", "2");
   ApplyAutoTypeUI("BtnAutoDBR", IsAutoDBR, "DBR", "3");
   ApplyAutoTypeUI("BtnAutoRBD", IsAutoRBD, "RBD", "4");
}
void ActionToggleAuto(const int which)
{
   string name = "";
   bool on = false;
   if(which == 1) { IsAutoRBR = !IsAutoRBR; on = IsAutoRBR; name = "RBR"; }
   else if(which == 2) { IsAutoDBD = !IsAutoDBD; on = IsAutoDBD; name = "DBD"; }
   else if(which == 3) { IsAutoDBR = !IsAutoDBR; on = IsAutoDBR; name = "DBR"; }
   else if(which == 4) { IsAutoRBD = !IsAutoRBD; on = IsAutoRBD; name = "RBD"; }
   else return;
   ApplyAllAutoUI();
   Print("Auto Limit ", name, ": ", on ? "ON" : "OFF");
}
void ApplySma35UI()
{
   if(ObjectFind(0, PREF+"BtnSma35") < 0) return;
   if(IsSma35)
   {
      ObjectSetString(0, PREF+"BtnSma35", OBJPROP_TEXT, "SMA 5: ON [5]");
      ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_BGCOLOR, clrGreen);
      ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_COLOR, clrWhite);
   }
   else
   {
      ObjectSetString(0, PREF+"BtnSma35", OBJPROP_TEXT, "SMA 5: OFF [5]");
      ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_BGCOLOR, clrGray);
      ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_COLOR, clrBlack);
   }
}
void ActionToggleSma35()
{
   IsSma35 = !IsSma35;
   if(!IsSma35)
   {
      g_lastSma35Bar = 0;
      DeleteBbPendingsTag("SMA5 Buy");
      DeleteBbPendingsTag("SMA5 Sell");
   }
   ApplySma35UI();
   Print("SMA 5 pending: ", IsSma35 ? "ON" : "OFF");
}
void ActionToggleEma9()
{
   IsEma9 = !IsEma9;
   if(!IsEma9)
   {
      g_lastEma9Bar = 0;
      DeleteBbPendingsTag("EMA9 Buy");
      DeleteBbPendingsTag("EMA9 Sell");
   }
   ApplyEmaLevelUI();
   Print("EMA 9 / SL 20 pending: ", IsEma9 ? "ON" : "OFF");
}
void ApplyEmaLevelUI()
{
   if(ObjectFind(0, PREF+"BtnEma9") >= 0)
   {
      ObjectSetString(0, PREF+"BtnEma9", OBJPROP_TEXT, IsEma9 ? "EMA 9: ON [G]" : "EMA 9: OFF [G]");
      ObjectSetInteger(0, PREF+"BtnEma9", OBJPROP_BGCOLOR, IsEma9 ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnEma9", OBJPROP_COLOR, IsEma9 ? clrWhite : clrBlack);
   }
   if(ObjectFind(0, PREF+"BtnEma50") >= 0)
   {
      ObjectSetString(0, PREF+"BtnEma50", OBJPROP_TEXT, IsEma50 ? "EMA 50: ON [E]" : "EMA 50: OFF [E]");
      ObjectSetInteger(0, PREF+"BtnEma50", OBJPROP_BGCOLOR, IsEma50 ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnEma50", OBJPROP_COLOR, IsEma50 ? clrWhite : clrBlack);
   }
   if(ObjectFind(0, PREF+"BtnEma100") >= 0)
   {
      ObjectSetString(0, PREF+"BtnEma100", OBJPROP_TEXT, IsEma100 ? "EMA 100: ON [F]" : "EMA 100: OFF [F]");
      ObjectSetInteger(0, PREF+"BtnEma100", OBJPROP_BGCOLOR, IsEma100 ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnEma100", OBJPROP_COLOR, IsEma100 ? clrWhite : clrBlack);
   }
}
void ActionToggleEma50()
{
   IsEma50 = !IsEma50;
   if(!IsEma50)
   {
      g_lastEma50Bar = 0;
      DeleteBbPendingsTag("EMA50 Buy");
      DeleteBbPendingsTag("EMA50 Sell");
   }
   ApplyEmaLevelUI();
   Print("EMA 50 / SL 100 pending: ", IsEma50 ? "ON" : "OFF");
}
void ActionToggleEma100()
{
   IsEma100 = !IsEma100;
   if(!IsEma100)
   {
      g_lastEma100Bar = 0;
      DeleteBbPendingsTag("EMA100 Buy");
      DeleteBbPendingsTag("EMA100 Sell");
   }
   ApplyEmaLevelUI();
   Print("EMA 100 / SL 200 pending: ", IsEma100 ? "ON" : "OFF");
}
void ApplyBbBandUI()
{
   if(ObjectFind(0, PREF+"BtnBbBuy") >= 0)
   {
      ObjectSetString(0, PREF+"BtnBbBuy", OBJPROP_TEXT, IsBbBuy ? "BB Buy: ON [6]" : "BB Buy: OFF [6]");
      ObjectSetInteger(0, PREF+"BtnBbBuy", OBJPROP_BGCOLOR, IsBbBuy ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnBbBuy", OBJPROP_COLOR, IsBbBuy ? clrWhite : clrBlack);
   }
   if(ObjectFind(0, PREF+"BtnBbSell") >= 0)
   {
      ObjectSetString(0, PREF+"BtnBbSell", OBJPROP_TEXT, IsBbSell ? "BB Sell: ON [7]" : "BB Sell: OFF [7]");
      ObjectSetInteger(0, PREF+"BtnBbSell", OBJPROP_BGCOLOR, IsBbSell ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnBbSell", OBJPROP_COLOR, IsBbSell ? clrWhite : clrBlack);
   }
   if(ObjectFind(0, PREF+"BtnBbLoBuy") >= 0)
   {
      ObjectSetString(0, PREF+"BtnBbLoBuy", OBJPROP_TEXT, IsBbLoBuy ? "BB Lo Buy: ON [8]" : "BB Lo Buy: OFF [8]");
      ObjectSetInteger(0, PREF+"BtnBbLoBuy", OBJPROP_BGCOLOR, IsBbLoBuy ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnBbLoBuy", OBJPROP_COLOR, IsBbLoBuy ? clrWhite : clrBlack);
   }
   if(ObjectFind(0, PREF+"BtnBbHiSell") >= 0)
   {
      ObjectSetString(0, PREF+"BtnBbHiSell", OBJPROP_TEXT, IsBbHiSell ? "BB Hi Sell: ON [9]" : "BB Hi Sell: OFF [9]");
      ObjectSetInteger(0, PREF+"BtnBbHiSell", OBJPROP_BGCOLOR, IsBbHiSell ? clrGreen : clrGray);
      ObjectSetInteger(0, PREF+"BtnBbHiSell", OBJPROP_COLOR, IsBbHiSell ? clrWhite : clrBlack);
   }
}
void ActionToggleBbBuy()
{
   IsBbBuy = !IsBbBuy;
   if(!IsBbBuy) DeleteBbPendings(true);
   ApplyBbBandUI();
   Print("BB Buy (mid band): ", IsBbBuy ? "ON" : "OFF");
}
void ActionToggleBbSell()
{
   IsBbSell = !IsBbSell;
   if(!IsBbSell) DeleteBbPendings(false);
   ApplyBbBandUI();
   Print("BB Sell (mid band): ", IsBbSell ? "ON" : "OFF");
}
void ActionToggleBbLoBuy()
{
   IsBbLoBuy = !IsBbLoBuy;
   if(!IsBbLoBuy) DeleteBbPendingsTag("BB Lo Buy");
   ApplyBbBandUI();
   Print("BB Lo Buy (lower->mid 1:1): ", IsBbLoBuy ? "ON" : "OFF");
}
void ActionToggleBbHiSell()
{
   IsBbHiSell = !IsBbHiSell;
   if(!IsBbHiSell) DeleteBbPendingsTag("BB Hi Sell");
   ApplyBbBandUI();
   Print("BB Hi Sell (upper->mid 1:1): ", IsBbHiSell ? "ON" : "OFF");
}
void ActionToggleDashboard()
{
   IsDashboardVisible = !IsDashboardVisible;
   ObjectSetString(0, PREF+"Hide", OBJPROP_TEXT, IsDashboardVisible ? "Hide [H]" : "Show [H]");
   for(int i = 0; i < ObjectsTotal(0); i++)
   {
      string name = ObjectName(0, i);
      if(StringFind(name, PREF) == 0 &&
         name != PREF+"Hide" &&
         name != PREF+"HideQuote" &&
         name != PREF+"Live_Clock" &&
         name != PREF+"Countdown" &&
         name != PREF+"HardStop" &&
         StringFind(name, PREF+"Block") != 0 &&
         name != PREF+"Skor1" &&
         name != PREF+"Skor2" &&
         name != PREF+"Quote1" &&
         name != PREF+"Quote2")
      {
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, IsDashboardVisible ? GetInitialY(name) : UI_OFFSCREEN);
      }
   }
   ObjectSetInteger(0, PREF+"Hide", OBJPROP_YDISTANCE, HEADER_Y + 4);
   ObjectSetInteger(0, PREF+"HideQuote", OBJPROP_YDISTANCE, HEADER_Y + 4);
   ObjectSetInteger(0, PREF+"Hide", OBJPROP_STATE, false);
}
void ActionToggleQuote()
{
   IsQuoteVisible = !IsQuoteVisible;
   ObjectSetString(0, PREF+"HideQuote", OBJPROP_TEXT, IsQuoteVisible ? "Hide Q [U]" : "Show Q [U]");
   ApplyQuoteVisibility();
   ObjectSetInteger(0, PREF+"HideQuote", OBJPROP_STATE, false);
}
void ActionReset()
{
   ObjectsDeleteAll(0, PREF+"Line_");
   ObjectsDeleteAll(0, PREF+"Calc_");
   ObjectsDeleteAll(0, PREF+"Layer_");
   ObjectsDeleteAll(0, ZONE_PREF);
   IsSDScanning = false;
   g_lastAutoZoneBar = 0;
   g_lastAutoRevBar = 0;
   ObjectSetString(0, PREF+"BtnScanSD", OBJPROP_TEXT, "Scan S&D [A]");
   ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_BGCOLOR, clrDarkGreen);
   if(IsAutoLot && ObjectFind(0, PREF+"LblCalcLot") >= 0)
      ObjectSetString(0, PREF+"LblCalcLot", OBJPROP_TEXT, "Lot setup: (draw line)");
   ChartRedraw();
}

bool HotkeyModifiersFree()
{
   return ((TerminalInfoInteger(TERMINAL_KEYSTATE_CONTROL) & 0x8000) == 0 &&
           (TerminalInfoInteger(TERMINAL_KEYSTATE_MENU) & 0x8000) == 0 &&
           (TerminalInfoInteger(TERMINAL_KEYSTATE_SHIFT) & 0x8000) == 0);
}

void HandleHotkey(const long key)
{
   if(!HotkeyModifiersFree()) return;

   if(key == 68) ActionDrawLine();           // D
   else if(key == 65) ActionScanSD();        // A
   else if(key == 66) ActionBuyOrder();      // B
   else if(key == 83) ActionSellOrder();     // S
   else if(key == 78) PlaceBuyNow();         // N
   else if(key == 77) PlaceSellNow();        // M
   else if(key == 81) ActionDelBuy();        // Q
   else if(key == 87) ActionDelSell();       // W
   else if(key == 80) ActionClosePositions(); // P
   else if(key == 79) ActionCloseOrders();   // O
   else if(key == 49) ActionToggleAuto(1);   // 1 RBR
   else if(key == 50) ActionToggleAuto(2);   // 2 DBD
   else if(key == 51) ActionToggleAuto(3);   // 3 DBR
   else if(key == 52) ActionToggleAuto(4);   // 4 RBD
   else if(key == 53) ActionToggleSma35();   // 5 SMA 5
   else if(key == 71) ActionToggleEma9();    // G EMA 9 / SL 20
   else if(key == 69) ActionToggleEma50();   // E EMA 50 / SL 100
   else if(key == 70) ActionToggleEma100();  // F EMA 100 / SL 200
   else if(key == 54) ActionToggleBbBuy();   // 6 BB Buy
   else if(key == 55) ActionToggleBbSell();  // 7 BB Sell
   else if(key == 56) ActionToggleBbLoBuy(); // 8 BB Lo Buy
   else if(key == 57) ActionToggleBbHiSell(); // 9 BB Hi Sell
   else if(key == 72) ActionToggleDashboard(); // H
   else if(key == 85) ActionToggleQuote();   // U
   else if(key == 82) ActionReset();         // R
   else if(key == 84) ActionToggleTpMode();  // T
   else if(key == 67) ActionToggleCutProfit(); // C
   else if(key == 76) ActionToggleCutLoss();   // L
   else return;

   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Event Handling                                                   |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_KEYDOWN)
   {
      HandleHotkey(lparam);
      return;
   }

   if(id == CHARTEVENT_OBJECT_DRAG) { 
      if(sparam == PREF+"Line_Floor" || sparam == PREF+"Line_Ceiling") CalculateAndDrawAll(); 
      ChartRedraw(); 
   }
   
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == PREF+"Hide") { 
         ActionToggleDashboard();
         ChartRedraw();
      }
      else if(sparam == PREF+"HideQuote") {
         ActionToggleQuote();
         ChartRedraw();
      }
      else if(sparam == PREF+"BtnLotMode") {
         if(IsAutoLot) g_lastRiskPct = GetInputValue("InpLot");
         else          g_lastManualLot = GetInputValue("InpLot");
         IsAutoLot = !IsAutoLot;
         ApplyLotModeUI();
         if(ObjectFind(0, PREF+"Line_Floor") >= 0 && ObjectFind(0, PREF+"Line_Ceiling") >= 0)
            CalculateAndDrawAll();
         ObjectSetInteger(0, PREF+"BtnLotMode", OBJPROP_STATE, false);
         ChartRedraw();
      }
      else if(sparam == PREF+"BtnDraw") { ActionDrawLine(); ObjectSetInteger(0, PREF+"BtnDraw", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnScanSD") {
         ActionScanSD();
         ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_STATE, false);
      }
      else if(sparam == PREF+"BtnBuyL") { ActionBuyOrder(); ObjectSetInteger(0, PREF+"BtnBuyL", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnSellL") { ActionSellOrder(); ObjectSetInteger(0, PREF+"BtnSellL", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BuyNow") { PlaceBuyNow(); ObjectSetInteger(0, PREF+"BuyNow", OBJPROP_STATE, false); }
      else if(sparam == PREF+"SellNow") { PlaceSellNow(); ObjectSetInteger(0, PREF+"SellNow", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnTpMode") { ActionToggleTpMode(); ObjectSetInteger(0, PREF+"BtnTpMode", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BtnCutProfit") { ActionToggleCutProfit(); ObjectSetInteger(0, PREF+"BtnCutProfit", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BtnCutLoss") { ActionToggleCutLoss(); ObjectSetInteger(0, PREF+"BtnCutLoss", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"DelBuy") {
         ActionDelBuy();
         ObjectSetInteger(0, PREF+"DelBuy", OBJPROP_STATE, false);
      }
      else if(sparam == PREF+"DelSell") {
         ActionDelSell();
         ObjectSetInteger(0, PREF+"DelSell", OBJPROP_STATE, false);
      }
      else if(sparam == PREF+"ClosePos") { ActionClosePositions(); ObjectSetInteger(0, PREF+"ClosePos", OBJPROP_STATE, false); }
      else if(sparam == PREF+"CloseOrd") { ActionCloseOrders(); ObjectSetInteger(0, PREF+"CloseOrd", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnAutoRBR") { ActionToggleAuto(1); ObjectSetInteger(0, PREF+"BtnAutoRBR", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnAutoDBD") { ActionToggleAuto(2); ObjectSetInteger(0, PREF+"BtnAutoDBD", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnAutoDBR") { ActionToggleAuto(3); ObjectSetInteger(0, PREF+"BtnAutoDBR", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnAutoRBD") { ActionToggleAuto(4); ObjectSetInteger(0, PREF+"BtnAutoRBD", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnSma35") { ActionToggleSma35(); ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnEma9") { ActionToggleEma9(); ObjectSetInteger(0, PREF+"BtnEma9", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnEma50") { ActionToggleEma50(); ObjectSetInteger(0, PREF+"BtnEma50", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnEma100") { ActionToggleEma100(); ObjectSetInteger(0, PREF+"BtnEma100", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnBbBuy") { ActionToggleBbBuy(); ObjectSetInteger(0, PREF+"BtnBbBuy", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnBbSell") { ActionToggleBbSell(); ObjectSetInteger(0, PREF+"BtnBbSell", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnBbLoBuy") { ActionToggleBbLoBuy(); ObjectSetInteger(0, PREF+"BtnBbLoBuy", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnBbHiSell") { ActionToggleBbHiSell(); ObjectSetInteger(0, PREF+"BtnBbHiSell", OBJPROP_STATE, false); }
      else if(sparam == PREF+"Reset") { ActionReset(); ObjectSetInteger(0, PREF+"Reset", OBJPROP_STATE, false); }
      // --- DETEKSI KLIK TOMBOL BULAT S&D ---
      else if(StringFind(sparam, ZONE_PREF + "BTN_") == 0) {
         if(ObjectFind(0, PREF+"Line_Floor") < 0 || ObjectFind(0, PREF+"Line_Ceiling") < 0) {
            CreateDrawingLines();
         }
         
         // Ambil nama kotak pasangan dengan memotong prefiks nama tombol
         string zoneSuffix = StringSubstr(sparam, StringLen(ZONE_PREF) + 4); 
         string rectName = ZONE_PREF + zoneSuffix;
         
         if(ObjectFind(0, rectName) >= 0) {
            double price1 = ObjectGetDouble(0, rectName, OBJPROP_PRICE, 0);
            double price2 = ObjectGetDouble(0, rectName, OBJPROP_PRICE, 1);

            // Proximal lebih dekat dengan harga terkini/open leg in, distal lebih jauh.
            double distal = (price1 < price2) ? price1 : price2;
            double proximal = (price1 > price2) ? price1 : price2;

            // Jika Demand (RBR)
            if(StringFind(sparam, "_RBR_") >= 0) {
               // Floor dari distal (garis bawah), Ceiling dari proximal (garis atas)
               ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, distal);
               ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, proximal);
            }
            // Jika Supply (DBD)
            else if(StringFind(sparam, "_DBD_") >= 0) {
               // Ceiling dari distal (garis atas), Floor dari proximal (garis bawah)
               ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, proximal);
               ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, distal);
            }
            // Jika DBR (Demand), Floor = distal, Ceiling = proximal
            else if(StringFind(sparam, "_DBR_") >= 0) {
               ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, distal);
               ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, proximal);
            }
            // Jika RBD (Supply), Ceiling = distal, Floor = proximal
            else if(StringFind(sparam, "_RBD_") >= 0) {
               ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, proximal);
               ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, distal);
            }

            CalculateAndDrawAll();
         }
         
         // Refresh status agar tombol teks siap menerima klik berulang tanpa macet
         ObjectSetInteger(0, sparam, OBJPROP_SELECTED, false);
         ObjectSetInteger(0, sparam, OBJPROP_SELECTABLE, false);
         ChartRedraw();
         ObjectSetInteger(0, sparam, OBJPROP_SELECTABLE, true);
         ChartRedraw();
      }
   }

   if(id == CHARTEVENT_OBJECT_ENDEDIT)
   {
      if(sparam == PREF+"InpLayers" || sparam == PREF+"InpLot")
      {
         if(ObjectFind(0, PREF+"Line_Floor") >= 0 && ObjectFind(0, PREF+"Line_Ceiling") >= 0)
            CalculateAndDrawAll();
         ApplyTpModeUI();
         ChartRedraw();
      }
   }
}

void TryAutoLimitFromZone(const string type, const double baseLow, const double baseHigh)
{
   bool isSnd = (type == "RBR" || type == "DBD");
   bool isRev = (type == "DBR" || type == "RBD");
   if(!AutoEnabledForType(type)) return;
   if(!isSnd && !isRev) return;
   if(baseLow <= 0.0 || baseHigh <= 0.0 || baseHigh <= baseLow) return;

   string emaReason = "";
   if(!EmaFilterAllows(type, emaReason))
   {
      Print("Auto Limit skip ", type, ": ", emaReason);
      return;
   }

   datetime zoneBar = iTime(_Symbol, _Period, 1);
   if(isSnd)
   {
      if(zoneBar > 0 && zoneBar == g_lastAutoZoneBar) return;
      g_lastAutoZoneBar = zoneBar;
   }
   else
   {
      if(zoneBar > 0 && zoneBar == g_lastAutoRevBar) return;
      g_lastAutoRevBar = zoneBar;
   }

   bool isBuy = (type == "RBR" || type == "DBR");
   string waitReason = "";
   if(IsLossCooldownActive(waitReason))
   {
      NotifyBlocked("Auto Limit " + type, waitReason);
      return;
   }

   if(ObjectFind(0, PREF+"Line_Floor") < 0 || ObjectFind(0, PREF+"Line_Ceiling") < 0)
      CreateDrawingLines();

   ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, baseLow);
   ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, baseHigh);
   CalculateAndDrawAll();

   if(isBuy)
   {
      Print("Auto Limit: ", type, " terbentuk. Pasang Buy Order.");
      PlaceBuyOrder();
   }
   else
   {
      Print("Auto Limit: ", type, " terbentuk. Pasang Sell Order.");
      PlaceSellOrder();
   }
}

// --- SHOW / HIDE QUOTE LABELS ---
void ApplyQuoteVisibility()
{
   int ySkor1  = IsQuoteVisible ? 75  : UI_OFFSCREEN;
   int ySkor2  = IsQuoteVisible ? 100 : UI_OFFSCREEN;
   int yQuote1 = IsQuoteVisible ? 125 : UI_OFFSCREEN;
   int yQuote2 = IsQuoteVisible ? 150 : UI_OFFSCREEN;

   if(ObjectFind(0, PREF + "Skor1")  >= 0) ObjectSetInteger(0, PREF + "Skor1",  OBJPROP_YDISTANCE, ySkor1);
   if(ObjectFind(0, PREF + "Skor2")  >= 0) ObjectSetInteger(0, PREF + "Skor2",  OBJPROP_YDISTANCE, ySkor2);
   if(ObjectFind(0, PREF + "Quote1") >= 0) ObjectSetInteger(0, PREF + "Quote1", OBJPROP_YDISTANCE, yQuote1);
   if(ObjectFind(0, PREF + "Quote2") >= 0) ObjectSetInteger(0, PREF + "Quote2", OBJPROP_YDISTANCE, yQuote2);
}

// --- HELPER MAKER OBJEK DASHBOARD NATIVE (ANTI-TEKS KEPOTONG) ---
void DrawNativeLabel(string name, string text, int x, int y, color clr)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_ZORDER, 11); // Set paling depan agar tidak tertutup objek S&D
   }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
}

// --- Logic S&D Scanner ---
void ScanSD() { 
   ObjectsDeleteAll(0, ZONE_PREF);
   int limit = 2000; 
   int zonesFound = 0; 
   string autoType = "";
   double autoLow = 0.0, autoHigh = 0.0;
   
   for(int i = 1; i < limit; i++) {
      if(zonesFound >= InpMaxZones) break;

      if(!IsImpulsive(i)) continue;
      
      int baseCount = 0;
      double baseHigh = 0, baseLow = 999999;
      
      for(int j = i + 1; j < i + 1 + InpMaxBase; j++) {
         if(IsBasing(j)) {
            baseCount++;
            baseHigh = (baseHigh == 0) ? iHigh(_Symbol, _Period, j) : MathMax(baseHigh, iHigh(_Symbol, _Period, j));
            baseLow = MathMin(baseLow, iLow(_Symbol, _Period, j));
         } else {
            break; 
         }
      }
      
      if(baseCount >= 1) {
         int legInIdx = i + 1 + baseCount;
         if(IsImpulsive(legInIdx)) {
            
            bool legInUp  = (iClose(_Symbol, _Period, legInIdx) > iOpen(_Symbol, _Period, legInIdx));
            bool legOutUp = (iClose(_Symbol, _Period, i) > iOpen(_Symbol, _Period, i));
            double legOutClose = iClose(_Symbol, _Period, i);
            
            string type = "";
            bool shouldDraw = false;

            if(legInUp && legOutUp)   { type = "RBR"; shouldDraw = InpShowRBR; }
            if(!legInUp && !legOutUp) { type = "DBD"; shouldDraw = InpShowDBD; }
            if(!legInUp && legOutUp)  { type = "DBR"; shouldDraw = InpShowDBR; }
            if(legInUp && !legOutUp)  { type = "RBD"; shouldDraw = InpShowRBD; }

            string emaReason = "";
            bool autoWanted = (i == 1) && AutoEnabledForType(type) && EmaFilterAllows(type, emaReason);
            if(!shouldDraw && !autoWanted) continue;

            // RBR/DBR: Close Leg Out di atas base | DBD/RBD: Close Leg Out di bawah base
            if((type == "RBR" || type == "DBR") && legOutClose <= baseHigh) continue;
            if((type == "DBD" || type == "RBD") && legOutClose >= baseLow) continue;

            // --- MITIGASI: PERSEN DARI LEBAR AREA YANG SUDAH TERMASUK HARGA ---
            double zoneWidth = baseHigh - baseLow;
            if(zoneWidth <= 0.0) continue;

            double deepestMit = 0.0;
            bool isFullMitigated = false;

            for(int k = i - 1; k >= 0; k--) {
               double candleHigh = iHigh(_Symbol, _Period, k);
               double candleLow  = iLow(_Symbol, _Period, k);

               if(legOutUp) {
                  if(candleLow < baseLow) {
                     isFullMitigated = true;
                     break;
                  }
                  if(candleLow <= baseHigh) {
                     double pen = baseHigh - MathMax(candleLow, baseLow);
                     if(pen > deepestMit) deepestMit = pen;
                  }
               } else {
                  if(candleHigh > baseHigh) {
                     isFullMitigated = true;
                     break;
                  }
                  if(candleHigh >= baseLow) {
                     double pen = MathMin(candleHigh, baseHigh) - baseLow;
                     if(pen > deepestMit) deepestMit = pen;
                  }
               }
            }

            if(isFullMitigated) continue;

            int mitPct = (int)MathRound(deepestMit / zoneWidth * 100.0);
            if(mitPct > 100) mitPct = 100;

            string labelText = "● Fresh " + type;
            if(mitPct > 0)
               labelText = "● " + IntegerToString(mitPct) + "% " + type;

            datetime startTime = iTime(_Symbol, _Period, i);
            datetime endTime = TimeCurrent() + (PeriodSeconds() * 8);

            string name = ZONE_PREF + type + "_" + IntegerToString(i);
            if(ObjectCreate(0, name, OBJ_RECTANGLE, 0, startTime, baseLow, endTime, baseHigh)) {
               color clr = legOutUp ? clrSkyBlue : clrLightSalmon;
               ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
               ObjectSetInteger(0, name, OBJPROP_FILL, true);
               ObjectSetInteger(0, name, OBJPROP_BACK, true);
               ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);

               string btnName = ZONE_PREF + "BTN_" + type + "_" + IntegerToString(i);
               datetime btnTime = iTime(_Symbol, _Period, 0) + PeriodSeconds(_Period) * 3;
               double lastPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);
               double btnPrice = lastPrice;
               if(lastPrice > baseHigh) btnPrice = baseHigh;
               else if(lastPrice < baseLow) btnPrice = baseLow;

               ObjectCreate(0, btnName, OBJ_TEXT, 0, btnTime, btnPrice);
               ObjectSetString(0, btnName, OBJPROP_TEXT, labelText);
               ObjectSetString(0, btnName, OBJPROP_FONT, "Arial Bold");
               ObjectSetInteger(0, btnName, OBJPROP_FONTSIZE, 10);
               ObjectSetInteger(0, btnName, OBJPROP_ANCHOR, ANCHOR_LEFT);

               color btnColor = legOutUp ? clrBlue : clrRed;
               if(mitPct > 0) btnColor = clrSlateGray;

               ObjectSetInteger(0, btnName, OBJPROP_COLOR, btnColor);
               ObjectSetInteger(0, btnName, OBJPROP_SELECTABLE, true);
               ObjectSetInteger(0, btnName, OBJPROP_SELECTED, false);

               zonesFound++;
               if(i == 1)
               {
                  autoType = type;
                  autoLow = baseLow;
                  autoHigh = baseHigh;
               }
            }
         }
      }
   }
   // Dipanggil setelah semua zona tergambar, supaya TP bisa dipotong ke zona lawan
   if(autoType != "")
      TryAutoLimitFromZone(autoType, autoLow, autoHigh);
   ChartRedraw();
}

bool IsImpulsive(int idx) { 
   double body = MathAbs(iClose(_Symbol, _Period, idx) - iOpen(_Symbol, _Period, idx)); 
   double range = MathAbs(iHigh(_Symbol, _Period, idx) - iLow(_Symbol, _Period, idx)); 
   if(range <= 0.0) return false;
   return (body > (range * InpImpulsiveRatio)); 
}

bool IsBasing(int idx) { 
   double body = MathAbs(iClose(_Symbol, _Period, idx) - iOpen(_Symbol, _Period, idx)); 
   double range = MathAbs(iHigh(_Symbol, _Period, idx) - iLow(_Symbol, _Period, idx)); 
   if(range <= 0.0) return false;
   if(body > (range * InpImpulsiveRatio)) return false;
   return (body <= (range * InpBasingRatio)); 
}

// --- Logic Trading ---
double GetSpreadPrice()
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double spread = ask - bid;
   if(spread <= 0.0)
      spread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * _Point;
   return spread;
}

// Indeks level TP untuk tiap order sesuai mode tombol TP
int TpIndexForLayer(const int layerIndex)
{
   if(g_tpMode == TPMODE_TP2) return 1;
   if(g_tpMode == TPMODE_TP3) return 2;
   return layerIndex;
}

double BuyTPByLayer(int layerIndex, double entry, double sl)
{
   double risk = entry - sl;
   if(risk <= 0.0) return 0.0;
   if(layerIndex == 0) return GetInputValue("Buy_TP1");
   if(layerIndex == 1) return GetInputValue("Buy_TP2");
   if(layerIndex == 2) return GetInputValue("Buy_TP3");
   if(layerIndex == 3) return entry + 4.0 * risk;
   return entry + 5.0 * risk;
}

double SellTPByLayer(int layerIndex, double entry, double sl)
{
   double risk = sl - entry;
   if(risk <= 0.0) return 0.0;
   if(layerIndex == 0) return GetInputValue("Sell_TP1");
   if(layerIndex == 1) return GetInputValue("Sell_TP2");
   if(layerIndex == 2) return GetInputValue("Sell_TP3");
   if(layerIndex == 3) return entry - 4.0 * risk;
   return entry - 5.0 * risk;
}

double NormalizeLot(double lot)
{
   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(stepLot <= 0.0) stepLot = 0.01;

   lot = MathFloor(lot / stepLot + 0.0000001) * stepLot;
   if(lot < minLot) lot = minLot;
   if(lot > maxLot) lot = maxLot;
   return lot;
}

double GetRiskBaseAmount()
{
   return AccountInfoDouble(ACCOUNT_EQUITY);
}

int GetLayerCount()
{
   int layers = (int)GetInputValue("InpLayers");
   if(layers < 1) layers = 1;
   if(layers > 3) layers = 3;
   return layers;
}

double GetSplitWeight(int layerIndex, int layerCount)
{
   if(layerCount <= 1)
      return (layerIndex == 0) ? 1.0 : 0.0;

   if(layerCount == 2)
      return (layerIndex == 0 || layerIndex == 1) ? 0.5 : 0.0;

   double w1 = (InpSplitLot1 > 0.0) ? InpSplitLot1 : 0.0;
   double w2 = (InpSplitLot2 > 0.0) ? InpSplitLot2 : 0.0;
   double w3 = (InpSplitLot3 > 0.0) ? InpSplitLot3 : 0.0;
   double sum3 = w1 + w2 + w3;
   if(sum3 <= 0.0) sum3 = 100.0;

   if(layerIndex == 0) return w1 / sum3;
   if(layerIndex == 1) return w2 / sum3;
   if(layerIndex == 2) return w3 / sum3;
   return 0.0;
}

double CalcLotPerSetup(ENUM_ORDER_TYPE orderType, double entry, double sl, double riskPct)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   if(entry <= 0.0 || sl <= 0.0 || MathAbs(entry - sl) <= 0.0)
      return NormalizeLot(minLot);

   double base = GetRiskBaseAmount();
   if(base <= 0.0) return NormalizeLot(minLot);

   double totalRiskMoney = base * riskPct / 100.0;

   double profit = 0.0;
   if(!OrderCalcProfit(orderType, _Symbol, 1.0, entry, sl, profit))
   {
      Print("OrderCalcProfit gagal. Error: ", GetLastError());
      return NormalizeLot(minLot);
   }

   double lossPerLot = MathAbs(profit);
   if(lossPerLot <= 0.0) return NormalizeLot(minLot);

   return NormalizeLot(totalRiskMoney / lossPerLot);
}

double GetResolvedLot(ENUM_ORDER_TYPE orderType, double entry, double sl)
{
   if(!IsAutoLot)
   {
      double lot = GetInputValue("InpLot");
      if(lot <= 0.0) return 0.0;
      return NormalizeLot(lot);
   }

   double riskPct = GetInputValue("InpLot");
   if(riskPct <= 0.0) riskPct = (InpRiskPerSetup > 0.0) ? InpRiskPerSetup : 0.12;

   return CalcLotPerSetup(orderType, entry, sl, riskPct);
}

double GetLayerLot(ENUM_ORDER_TYPE orderType, double entry, double sl, int layerIndex)
{
   double setupLot = GetResolvedLot(orderType, entry, sl);
   if(setupLot <= 0.0) return 0.0;
   double w = GetSplitWeight(layerIndex, GetLayerCount());
   if(w <= 0.0) return 0.0;
   return NormalizeLot(setupLot * w);
}

string FormatLayerLots(ENUM_ORDER_TYPE orderType, double entry, double sl)
{
   int n = GetLayerCount();
   string s = "";
   for(int i = 0; i < n; i++)
   {
      if(i > 0) s += "/";
      s += DoubleToString(GetLayerLot(orderType, entry, sl, i), 2);
   }
   return s;
}

double CalcSetupRiskUSD(ENUM_ORDER_TYPE orderType, double entry, double sl)
{
   int n = GetLayerCount();
   double total = 0.0;
   for(int i = 0; i < n; i++)
      total += CalcRiskUSD(orderType, entry, sl, GetLayerLot(orderType, entry, sl, i), 1);
   return total;
}

datetime ServerNow()
{
   datetime t = TimeTradeServer();
   if(t <= 0) t = TimeGMT();
   if(t <= 0) t = TimeCurrent();
   return t;
}

int TodayKey()
{
   MqlDateTime dt;
   TimeToStruct(ServerNow(), dt);
   return dt.year * 10000 + dt.mon * 100 + dt.day;
}

datetime DayStartTime()
{
   MqlDateTime dt;
   TimeToStruct(ServerNow(), dt);
   dt.hour = 0;
   dt.min  = 0;
   dt.sec  = 0;
   return StructToTime(dt);
}

string GVDayName()     { return "SNDQR_DAY_" + IntegerToString(InpMagicNumber); }
string GVStartEqName() { return "SNDQR_STARTEQ_" + IntegerToString(InpMagicNumber); }
string GVHaltName()    { return "SNDQR_HALT_" + IntegerToString(InpMagicNumber); }

void EnsureDayState()
{
   int today = TodayKey();
   string dayName = GVDayName();
   if(!GlobalVariableCheck(dayName) || (int)GlobalVariableGet(dayName) != today)
   {
      int haltDay = GlobalVariableCheck(GVHaltName()) ? (int)GlobalVariableGet(GVHaltName()) : 0;
      GlobalVariableSet(dayName, (double)today);
      GlobalVariableSet(GVStartEqName(), AccountInfoDouble(ACCOUNT_EQUITY));
      if(haltDay != 0 && haltDay != today)
      {
         GlobalVariableSet(GVHaltName(), 0.0);
         Print("Hard Daily Stop reset. Trading aktif lagi (hari baru server 00:00).");
      }
   }
}

int CountPositionsOpenedToday()
{
   datetime from = DayStartTime();
   int count = 0;
   if(!HistorySelect(from, ServerNow()))
      return 0;

   int total = HistoryDealsTotal();
   for(int i = 0; i < total; i++)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;
      if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) continue;
      if((ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagicNumber) continue;

      long dtype = HistoryDealGetInteger(ticket, DEAL_TYPE);
      if(dtype != DEAL_TYPE_BUY && dtype != DEAL_TYPE_SELL) continue;

      long entry = HistoryDealGetInteger(ticket, DEAL_ENTRY);
      if(entry != DEAL_ENTRY_IN && entry != DEAL_ENTRY_INOUT) continue;

      count++;
   }
   return count;
}

int CountOpenSimultaneous()
{
   int n = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      n++;
   }
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(!OrderSelect(t)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      n++;
   }
   return n;
}

bool WouldExceedDailyPositionLimit(const int extraPositions, string &reason)
{
   int extra = (extraPositions > 0) ? extraPositions : 1;

   int trades = CountPositionsOpenedToday();
   if(InpMaxTradesPerDay > 0 && (trades >= InpMaxTradesPerDay || trades + extra > InpMaxTradesPerDay))
   {
      reason = "Max trades per hari: " + IntegerToString(trades) + "/"
             + IntegerToString(InpMaxTradesPerDay) + " (history hari ini)";
      return true;
   }

   int openNow = CountOpenSimultaneous();
   if(InpMaxOpenSimultaneous > 0 && (openNow >= InpMaxOpenSimultaneous || openNow + extra > InpMaxOpenSimultaneous))
   {
      reason = "Max posisi/order terbuka: " + IntegerToString(openNow) + "/"
             + IntegerToString(InpMaxOpenSimultaneous) + " (mau tambah "
             + IntegerToString(extra) + ")";
      return true;
   }
   return false;
}

double GetEADailyPnL()
{
   datetime from = DayStartTime();
   double pnl = 0.0;
   if(HistorySelect(from, ServerNow()))
   {
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
      {
         ulong ticket = HistoryDealGetTicket(i);
         if(ticket == 0) continue;
         if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) continue;
         if((ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagicNumber) continue;
         long dtype = HistoryDealGetInteger(ticket, DEAL_TYPE);
         if(dtype != DEAL_TYPE_BUY && dtype != DEAL_TYPE_SELL) continue;
         pnl += HistoryDealGetDouble(ticket, DEAL_PROFIT);
         pnl += HistoryDealGetDouble(ticket, DEAL_SWAP);
         pnl += HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      }
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      pnl += PositionGetDouble(POSITION_PROFIT);
      pnl += PositionGetDouble(POSITION_SWAP);
   }
   return pnl;
}

double GetAccountDailyPnL()
{
   datetime from = DayStartTime();
   double pnl = 0.0;
   if(HistorySelect(from, ServerNow()))
   {
      int total = HistoryDealsTotal();
      for(int i = 0; i < total; i++)
      {
         ulong ticket = HistoryDealGetTicket(i);
         if(ticket == 0) continue;
         long dtype = HistoryDealGetInteger(ticket, DEAL_TYPE);
         if(dtype != DEAL_TYPE_BUY && dtype != DEAL_TYPE_SELL) continue;
         pnl += HistoryDealGetDouble(ticket, DEAL_PROFIT);
         pnl += HistoryDealGetDouble(ticket, DEAL_SWAP);
         pnl += HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      }
   }

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      pnl += PositionGetDouble(POSITION_PROFIT);
      pnl += PositionGetDouble(POSITION_SWAP);
   }
   return pnl;
}

double GetDailyPnLPercent()
{
   EnsureDayState();
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double startEq = GlobalVariableCheck(GVStartEqName()) ? GlobalVariableGet(GVStartEqName()) : 0.0;
   if(startEq <= 0.0) startEq = equity;
   if(startEq <= 0.0) return 0.0;
   return (equity - startEq) / startEq * 100.0;
}

bool IsHardStopActive()
{
   if(!InpHardDailyStop) return false;
   EnsureDayState();
   if(!GlobalVariableCheck(GVHaltName())) return false;
   return ((int)GlobalVariableGet(GVHaltName()) == TodayKey());
}

void FlattenAccount()
{
   for(int pass = 0; pass < 3; pass++)
   {
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong t = PositionGetTicket(i);
         if(!PositionSelectByTicket(t)) continue;
         if(!trade.PositionClose(t))
            Print("Hard Daily Stop: gagal close posisi #", t, " ", trade.ResultRetcodeDescription());
      }
      for(int i = OrdersTotal() - 1; i >= 0; i--)
      {
         ulong t = OrderGetTicket(i);
         if(!OrderSelect(t)) continue;
         if(!trade.OrderDelete(t))
            Print("Hard Daily Stop: gagal hapus order #", t, " ", trade.ResultRetcodeDescription());
      }
   }
}

void UpdateHardStopLabel()
{
   double pct = GetDailyPnLPercent();
   string posTxt = "  |  trades " + IntegerToString(CountPositionsOpenedToday()) + "/"
                 + IntegerToString(InpMaxTradesPerDay)
                 + "  |  open " + IntegerToString(CountOpenSimultaneous()) + "/"
                 + IntegerToString(InpMaxOpenSimultaneous);
   string txt;
   color clr;
   if(IsHardStopActive())
   {
      txt = "HARD DAILY STOP " + DoubleToString(pct, 2) + "%  | OFF until 00:00 server" + posTxt;
      clr = clrOrangeRed;
   }
   else
   {
      txt = "Daily PnL " + DoubleToString(pct, 2) + "%  (incl. floating)" + posTxt;
      if((CountPositionsOpenedToday() >= InpMaxTradesPerDay && InpMaxTradesPerDay > 0) ||
         (CountOpenSimultaneous() >= InpMaxOpenSimultaneous && InpMaxOpenSimultaneous > 0))
         clr = clrOrangeRed;
      else if(pct <= -InpMaxDailyLossPercent * 0.7) clr = clrOrange;
      else if(pct < 0.0) clr = clrDarkOrange;
      else clr = clrForestGreen;
   }
   DrawNativeLabel(PREF + "HardStop", txt, (PANEL_W + 20), 25, clr);
}

void TriggerHardDailyStop(const double pnlPct)
{
   bool firstTrigger = !IsHardStopActive();
   GlobalVariableSet(GVHaltName(), (double)TodayKey());
   FlattenAccount();
   UpdateHardStopLabel();
   if(firstTrigger)
   {
      string msg = "HARD DAILY STOP: Daily PnL (incl. floating) "
                 + DoubleToString(pnlPct, 2) + "% <= -"
                 + DoubleToString(InpMaxDailyLossPercent, 2)
                 + "%. Semua posisi/order ditutup. Trading disable sampai 00:00 server.";
      Print(msg);
      Alert(msg);
   }
}

void CheckHardDailyStop()
{
   EnsureDayState();
   if(!InpHardDailyStop || InpMaxDailyLossPercent <= 0.0)
   {
      if(GlobalVariableCheck(GVHaltName()) && GlobalVariableGet(GVHaltName()) != 0.0)
      {
         GlobalVariableSet(GVHaltName(), 0.0);
         Print("Hard Daily Stop OFF. Kunci harian dilepas, trading aktif lagi.");
      }
      UpdateHardStopLabel();
      return;
   }

   if(IsHardStopActive())
   {
      if(PositionsTotal() > 0 || OrdersTotal() > 0)
         FlattenAccount();
      UpdateHardStopLabel();
      return;
   }

   double pnlPct = GetDailyPnLPercent();
   if(pnlPct <= -InpMaxDailyLossPercent)
      TriggerHardDailyStop(pnlPct);
   else
      UpdateHardStopLabel();
}

bool IsBuyPendingType(const long type)
{
   return (type == ORDER_TYPE_BUY_LIMIT || type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_BUY_STOP_LIMIT);
}

bool IsSellPendingType(const long type)
{
   return (type == ORDER_TYPE_SELL_LIMIT || type == ORDER_TYPE_SELL_STOP || type == ORDER_TYPE_SELL_STOP_LIMIT);
}

// Waktu berakhirnya jeda akibat loss berurutan hari ini (0 = tidak pernah terpicu).
// Dihitung dari history, jadi tidak hilang saat EA di-restart atau tombol Reset.
datetime LossCooldownUntil()
{
   if(InpLossStreakLimit <= 0 || InpLossCooldownMinutes <= 0) return 0;

   static datetime cachedAt = 0;
   static datetime cachedUntil = 0;
   if(TimeLocal() == cachedAt) return cachedUntil;

   datetime dayStart = DayStartTime();
   // 7 hari ke belakang untuk mengenali posisi lama yang ditutup hari ini
   if(!HistorySelect(dayStart - 7 * 86400, ServerNow() + 60)) return cachedUntil;

   long ids[];
   int idCount = 0, streak = 0;
   double groupPnl = 0.0;
   datetime groupStart = 0, groupEnd = 0, triggeredAt = 0;
   int total = HistoryDealsTotal();

   // i == total: putaran tambahan untuk menutup grup terakhir
   for(int i = 0; i <= total; i++)
   {
      ulong ticket = 0;
      datetime t = 0;
      if(i < total)
      {
         ticket = HistoryDealGetTicket(i);
         if(ticket == 0) continue;
         if(HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol) continue;
         long entry = HistoryDealGetInteger(ticket, DEAL_ENTRY);
         long posId = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
         if(entry == DEAL_ENTRY_IN)
         {
            if((ulong)HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagicNumber) continue;
            ArrayResize(ids, idCount + 1, 64);
            ids[idCount++] = posId;
            continue;
         }
         // Close manual bermagic 0, jadi dicocokkan lewat ID posisi
         bool mine = false;
         for(int k = 0; k < idCount && !mine; k++)
            mine = (ids[k] == posId);
         if(!mine) continue;
         t = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
         if(t < dayStart) continue;
      }

      bool closeGroup = (groupStart > 0 &&
                         (i == total || InpLossGroupSeconds <= 0 || t - groupStart > InpLossGroupSeconds));
      if(closeGroup)
      {
         if(groupPnl < 0.0) streak++;
         else if(groupPnl > 0.0) streak = 0;
         if(streak >= InpLossStreakLimit)
         {
            triggeredAt = groupEnd;
            streak = 0;
         }
         groupStart = 0;
         groupPnl = 0.0;
      }
      if(i == total) break;

      if(groupStart == 0) groupStart = t;
      groupEnd = t;
      groupPnl += HistoryDealGetDouble(ticket, DEAL_PROFIT)
                + HistoryDealGetDouble(ticket, DEAL_SWAP)
                + HistoryDealGetDouble(ticket, DEAL_COMMISSION);
   }

   cachedAt = TimeLocal();
   cachedUntil = (triggeredAt > 0) ? triggeredAt + InpLossCooldownMinutes * 60 : 0;
   return cachedUntil;
}

bool IsLossCooldownActive(string &reason)
{
   datetime until = LossCooldownUntil();
   datetime now = ServerNow();
   if(until <= 0 || now >= until) return false;
   int left = (int)(until - now);
   reason = IntegerToString(InpLossStreakLimit) + "x loss berurutan, jeda "
          + IntegerToString(InpLossCooldownMinutes) + " menit (sisa "
          + StringFormat("%02d:%02d", left / 60, left % 60) + ")";
   return true;
}

// Alert sekali saat jeda baru terpicu
void CheckLossCooldown()
{
   string reason = "";
   if(!IsLossCooldownActive(reason)) return;
   datetime until = LossCooldownUntil();
   if(until == g_alertedCooldownUntil) return;
   g_alertedCooldownUntil = until;
   NotifyBlocked("Open posisi", reason);
}

void NotifyBlocked(const string action, const string reason)
{
   g_blockReason = reason;
   g_blockShowUntil = TimeLocal() + 30;
   UpdateBlockLabel();
   Alert(action + " diblok: " + reason + " | " + BLOCK_WARNING);
}

// Label tetap tampil selama jeda loss aktif, selain itu 30 detik
void UpdateBlockLabel()
{
   string reason = "";
   if(!IsLossCooldownActive(reason))
   {
      if(g_blockShowUntil == 0 || TimeLocal() >= g_blockShowUntil || StringFind(g_blockReason, "loss berurutan") >= 0)
      {
         ObjectsDeleteAll(0, PREF+"Block");
         return;
      }
      reason = g_blockReason;
   }
   // OBJ_LABEL maksimal 63 karakter dan tidak mendukung "\n", jadi satu label per baris
   string text = "TIDAK BISA OPEN POSISI\n" + reason + "\n" + BLOCK_WARNING;
   StringReplace(text, " (selisih", "\n(selisih"); // detail range di baris sendiri
   string lines[];
   int total = StringSplit(text, '\n', lines);
   for(int i = 0; i < total; i++)
      DrawNativeLabel(PREF+"Block"+IntegerToString(i + 1), lines[i], (PANEL_W + 20), 180 + i * 20, clrRed);
   for(int i = total; i < 5; i++)
      ObjectDelete(0, PREF+"Block"+IntegerToString(i + 1));
}

// --- Cut Profit ---
// Buy: supply proximal (base low). Sell: demand proximal (base high).
double FindOppositeCutPrice(const bool isBuy, const double fromPrice, const double tpLimit)
{
   double cut = 0.0;
   int total = ObjectsTotal(0, 0, OBJ_RECTANGLE);
   for(int i = 0; i < total; i++)
   {
      string name = ObjectName(0, i, 0, OBJ_RECTANGLE);
      if(StringFind(name, ZONE_PREF) != 0) continue;

      double p1 = ObjectGetDouble(0, name, OBJPROP_PRICE, 0);
      double p2 = ObjectGetDouble(0, name, OBJPROP_PRICE, 1);
      bool supply = (StringFind(name, "_DBD_") >= 0 || StringFind(name, "_RBD_") >= 0);
      bool demand = (StringFind(name, "_RBR_") >= 0 || StringFind(name, "_DBR_") >= 0);

      if(isBuy && supply)
      {
         double proximal = MathMin(p1, p2);
         if(proximal > fromPrice && proximal < tpLimit && (cut == 0.0 || proximal < cut))
            cut = proximal;
      }
      else if(!isBuy && demand)
      {
         double proximal = MathMax(p1, p2);
         if(proximal < fromPrice && proximal > tpLimit && (cut == 0.0 || proximal > cut))
            cut = proximal;
      }
   }
   return cut;
}

double ClipTpToOppositeZone(const bool isBuy, const double entry, const double tp)
{
   if(g_cutMode != CUT_SND || !IsSDScanning) return tp;
   double cut = FindOppositeCutPrice(isBuy, entry, tp);
   if(cut <= 0.0) return tp;

   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(MathAbs(cut - entry) <= stops) return tp;
   return NormalizeDouble(cut, _Digits);
}

// Potong TP posisi terbuka ke zona lawan yang berada di sisi profit
void ManageOppositeZoneCutProfit()
{
   if(g_cutMode != CUT_SND || !IsSDScanning) return;
   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      bool isBuy  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);
      double tp   = PositionGetDouble(POSITION_TP);
      double mark = SymbolInfoDouble(_Symbol, isBuy ? SYMBOL_BID : SYMBOL_ASK);
      double from = isBuy ? MathMax(mark, open) : MathMin(mark, open);
      double tpLimit = (tp > 0.0) ? tp : (isBuy ? DBL_MAX : 0.0);

      double cut = FindOppositeCutPrice(isBuy, from, tpLimit);
      if(cut <= 0.0 || MathAbs(cut - mark) <= stops) continue;
      cut = NormalizeDouble(cut, _Digits);
      if(tp > 0.0 && MathAbs(cut - tp) < _Point) continue;

      if(trade.PositionModify(ticket, sl, cut))
         Print("TP dipotong ke S&D lawan @ ", DoubleToString(cut, _Digits), " ticket ", ticket);
   }
}

// Tutup posisi yang sedang PROFIT saat harga (Bid) menyentuh / memotong EMA terpilih
void ManageEmaCutProfit()
{
   if(g_cutMode < CUT_EMA20 || g_cutMode > CUT_EMA200) return;
   int idx = (int)g_cutMode - (int)CUT_EMA20;

   double ema[1];
   if(CopyBuffer(g_cutEmaHandle[idx], 0, 0, 1, ema) != 1) return;

   double diff = SymbolInfoDouble(_Symbol, SYMBOL_BID) - ema[0];
   bool touched = (diff == 0.0) || (g_cutPrevDiff < 0.0 && diff > 0.0) || (g_cutPrevDiff > 0.0 && diff < 0.0);
   if(diff != 0.0) g_cutPrevDiff = diff;
   if(!touched) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(PositionGetDouble(POSITION_PROFIT) + PositionGetDouble(POSITION_SWAP) <= 0.0) continue;

      if(trade.PositionClose(ticket))
         Print("Cut profit sentuh EMA ", g_cutPeriods[idx], " ticket ", ticket);
      else
         Print("Cut profit EMA gagal ticket ", ticket, ": ", trade.ResultRetcodeDescription());
   }
}

// Tutup posisi saat harga mencapai TP0.5/1/2/3 (0.5R/1R/2R/3R) dari entry & SL awalnya
void ManageTpCutProfit()
{
   if(g_cutMode < CUT_TP05 || g_cutMode > CUT_TP3) return;
   if(GetTickCount64() - g_cutModeChangedMs < CUT_TP_DELAY_MS) return;
   double level = (g_cutMode == CUT_TP05) ? 0.5 : (double)((int)g_cutMode - (int)CUT_TP1 + 1);
   string levelName = "TP" + DoubleToString(level, (g_cutMode == CUT_TP05) ? 1 : 0);

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      bool isBuy  = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double open = PositionGetDouble(POSITION_PRICE_OPEN);
      double sl   = PositionGetDouble(POSITION_SL);

      // SL awal diambil dari order pembuka, supaya SL yang sudah digeser tidak mengubah level TP
      ulong orderId = (ulong)PositionGetInteger(POSITION_IDENTIFIER);
      if(HistoryOrderSelect(orderId))
      {
         double firstSl = HistoryOrderGetDouble(orderId, ORDER_SL);
         if(firstSl > 0.0) sl = firstSl;
      }

      double risk = isBuy ? open - sl : sl - open;
      if(sl <= 0.0 || risk <= 0.0) continue;

      double target = isBuy ? open + level * risk : open - level * risk;
      double mark = SymbolInfoDouble(_Symbol, isBuy ? SYMBOL_BID : SYMBOL_ASK);
      if(isBuy ? (mark < target) : (mark > target)) continue;

      if(trade.PositionClose(ticket))
         Print("Cut profit ", levelName, " @ ", DoubleToString(mark, _Digits), " ticket ", ticket);
      else
         Print("Cut profit ", levelName, " gagal ticket ", ticket, ": ", trade.ResultRetcodeDescription());
   }
}

void CloseOnBodyBreak(const double level, const bool buyBreakDown, const bool sellBreakUp, const string label)
{
   if(level <= 0.0) return;
   double open1 = iOpen(_Symbol, PERIOD_CURRENT, 1);
   double close1 = iClose(_Symbol, PERIOD_CURRENT, 1);
   if(open1 <= 0.0 || close1 <= 0.0) return;

   datetime closedBar = iTime(_Symbol, PERIOD_CURRENT, 1);
   bool bodyBreakDown = (open1 > level && close1 < level);
   bool bodyBreakUp   = (open1 < level && close1 > level);
   if(!bodyBreakDown && !bodyBreakUp) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      datetime posTime = (datetime)PositionGetInteger(POSITION_TIME);
      if(closedBar > 0 && posTime >= iTime(_Symbol, PERIOD_CURRENT, 0)) continue;

      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      if(isBuy && (!buyBreakDown || !bodyBreakDown)) continue;
      if(!isBuy && (!sellBreakUp || !bodyBreakUp)) continue;

      if(trade.PositionClose(ticket))
         Print("CutLoss ", label, ": body break ", (isBuy ? "turun" : "naik"),
               " @ ", DoubleToString(close1, _Digits), " ticket ", ticket);
      else
         Print("CutLoss ", label, " gagal ticket ", ticket, ": ", trade.ResultRetcodeDescription());
   }
}

void ManageCutLossSma5()
{
   if(g_cutLossMode == CUTLOSS_OFF) return;

   if(g_cutLossMode == CUTLOSS_SMA5)
   {
      if(g_sma5Handle == INVALID_HANDLE) return;
      double sma[1];
      if(CopyBuffer(g_sma5Handle, 0, 1, 1, sma) != 1 || sma[0] <= 0.0) return;
      CloseOnBodyBreak(sma[0], true, true, "SMA5");
      return;
   }

   if(g_bbHandle == INVALID_HANDLE) return;
   if(g_cutLossMode == CUTLOSS_BBMID)
   {
      double mid[1];
      if(CopyBuffer(g_bbHandle, 0, 1, 1, mid) != 1 || mid[0] <= 0.0) return;
      CloseOnBodyBreak(mid[0], true, true, "BB Mid");
      return;
   }

   if(g_cutLossMode == CUTLOSS_BBOUTER)
   {
      double upper[1], lower[1];
      if(CopyBuffer(g_bbHandle, 1, 1, 1, upper) != 1 || upper[0] <= 0.0) return;
      if(CopyBuffer(g_bbHandle, 2, 1, 1, lower) != 1 || lower[0] <= 0.0) return;
      CloseOnBodyBreak(lower[0], true, false, "BB Lower");
      CloseOnBodyBreak(upper[0], false, true, "BB Upper");
   }
}

void ManageSma35Entry()
{
   ManageMaLevelPending(IsSma35, g_sma5Handle, g_sma20Handle, "SMA5 Buy", "SMA5 Sell", "SMA 5", "SMA 20", g_lastSma35Bar);
}

void ManageMaLevelPending(const bool enabled, const int entryH, const int slH,
                          const string buyCmt, const string sellCmt, const string label, const string slName,
                          datetime &skipBar)
{
   if(!enabled)
   {
      DeleteBbPendingsTag(buyCmt);
      DeleteBbPendingsTag(sellCmt);
      return;
   }
   if(entryH == INVALID_HANDLE || slH == INVALID_HANDLE) return;

   double entryBuf[1], slBuf[1];
   if(CopyBuffer(entryH, 0, 0, 1, entryBuf) != 1 || entryBuf[0] <= 0.0) return;
   if(CopyBuffer(slH, 0, 0, 1, slBuf) != 1 || slBuf[0] <= 0.0) return;

   double minDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freeze  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   if(freeze > minDist) minDist = freeze;
   if(minDist < _Point) minDist = _Point;

   double entry = NormalizeDouble(entryBuf[0], _Digits);
   double sl    = NormalizeDouble(slBuf[0], _Digits);
   double tp    = NormalizeDouble(3.0 * entry - 2.0 * sl, _Digits);

   bool geomBuy  = (sl < entry && tp > entry && (entry - sl) >= minDist && (tp - entry) >= minDist);
   bool geomSell = (sl > entry && tp < entry && tp > 0.0 && (sl - entry) >= minDist && (entry - tp) >= minDist);

   string emaReason = "";
   bool emaBuy  = EmaFilterAllowsEntry(true, emaReason);
   bool emaSell = EmaFilterAllowsEntry(false, emaReason);
   bool wantBuy  = geomBuy && emaBuy;
   bool wantSell = geomSell && emaSell;

   if(!wantBuy)  DeleteBbPendingsTag(buyCmt);
   if(!wantSell) DeleteBbPendingsTag(sellCmt);

   if(!wantBuy && !wantSell)
   {
      datetime bar0 = iTime(_Symbol, PERIOD_CURRENT, 0);
      if(bar0 > 0 && bar0 != skipBar)
      {
         skipBar = bar0;
         if(emaBuy && !geomBuy)
            Print(label, ": Buy Limit skip — entry harus di atas ", slName,
                  ". entry=", DoubleToString(entry, _Digits), " SL=", DoubleToString(sl, _Digits));
         else if(emaSell && !geomSell)
            Print(label, ": Sell Limit skip — entry harus di bawah ", slName,
                  ". entry=", DoubleToString(entry, _Digits), " SL=", DoubleToString(sl, _Digits));
         else if(!emaBuy)
            Print(label, ": Buy skip — ", emaReason);
         else
            Print(label, ": skip geometri SL/TP");
      }
      return;
   }

   if(wantBuy)  PlaceOrUpdateMaPending(true,  entry, sl, tp, minDist, buyCmt);
   if(wantSell) PlaceOrUpdateMaPending(false, entry, sl, tp, minDist, sellCmt);
}

void PlaceOrUpdateMaPending(const bool isBuy, const double entry, const double sl, const double tp, const double minDist, const string cmt)
{
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool useStop = isBuy ? (ask < entry) : (bid > entry);
   double mkt = isBuy ? ask : bid;
   if(MathAbs(mkt - entry) < minDist) return;

   ulong existing = FindBbPendingTag(cmt);
   if(existing > 0 && OrderSelect(existing))
   {
      long otype = OrderGetInteger(ORDER_TYPE);
      bool isStop = (otype == ORDER_TYPE_BUY_STOP || otype == ORDER_TYPE_SELL_STOP);
      if(isStop != useStop)
      {
         trade.OrderDelete(existing);
         existing = 0;
      }
      else
      {
         double op  = OrderGetDouble(ORDER_PRICE_OPEN);
         double osl = OrderGetDouble(ORDER_SL);
         double otp = OrderGetDouble(ORDER_TP);
         if(MathAbs(op - entry) < _Point && MathAbs(osl - sl) < _Point && MathAbs(otp - tp) < _Point)
            return;
         if(trade.OrderModify(existing, entry, sl, tp, ORDER_TIME_GTC, 0))
            return;
         return;
      }
   }

   if(HasBbPositionTag(cmt, isBuy)) return;

   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) return;

   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lot = GetResolvedLot(ot, entry, sl);
   if(lot <= 0.0) return;

   bool ok = false;
   if(isBuy)
      ok = useStop ? trade.BuyStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else
      ok = useStop ? trade.SellStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);

   if(ok)
      Print(cmt, " pending ", (useStop ? "Stop" : "Limit"),
            " @ ", entry, " SL=", sl, " TP 1:2=", tp, " Lot=", lot);
   else
      Print(cmt, " gagal: ", trade.ResultRetcodeDescription());
}

string BbComment(const bool isBuy) { return isBuy ? "BB Buy" : "BB Sell"; }
string BbOuterComment(const bool isBuy) { return isBuy ? "BB Lo Buy" : "BB Hi Sell"; }

ulong FindBbPendingTag(const string tag)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(!OrderSelect(t)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      if(OrderGetString(ORDER_COMMENT) != tag) continue;
      return t;
   }
   return 0;
}

ulong FindBbPending(const bool isBuy) { return FindBbPendingTag(BbComment(isBuy)); }

bool HasBbPositionTag(const string tag, const bool isBuy)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      if(PositionGetString(POSITION_COMMENT) != tag) continue;
      long ptype = PositionGetInteger(POSITION_TYPE);
      if(isBuy && ptype == POSITION_TYPE_BUY) return true;
      if(!isBuy && ptype == POSITION_TYPE_SELL) return true;
   }
   return false;
}

bool HasBbPosition(const bool isBuy) { return HasBbPositionTag(BbComment(isBuy), isBuy); }

void DeleteBbPendingsTag(const string tag)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(!OrderSelect(t)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      if(OrderGetString(ORDER_COMMENT) != tag) continue;
      trade.OrderDelete(t);
   }
}

void DeleteBbPendings(const bool isBuy) { DeleteBbPendingsTag(BbComment(isBuy)); }

void ManageOneBbSide(const bool isBuy)
{
   if(g_bbHandle == INVALID_HANDLE) return;

   double mid[1], upper[1], lower[1];
   if(CopyBuffer(g_bbHandle, 0, 0, 1, mid) != 1 || mid[0] <= 0.0) return;
   if(CopyBuffer(g_bbHandle, 1, 0, 1, upper) != 1 || upper[0] <= 0.0) return;
   if(CopyBuffer(g_bbHandle, 2, 0, 1, lower) != 1 || lower[0] <= 0.0) return;
   if(upper[0] <= mid[0] || mid[0] <= lower[0]) return;

   double entry = NormalizeDouble(mid[0], _Digits);
   double sl    = NormalizeDouble(isBuy ? lower[0] : upper[0], _Digits);
   double tp    = NormalizeDouble(isBuy ? upper[0] : lower[0], _Digits);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freeze  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   if(freeze > minDist) minDist = freeze;
   if(minDist < _Point) minDist = _Point;

   if(isBuy)
   {
      if(sl >= entry || tp <= entry) return;
      if((entry - sl) < minDist || (tp - entry) < minDist) return;
   }
   else
   {
      if(sl <= entry || tp >= entry) return;
      if((sl - entry) < minDist || (entry - tp) < minDist) return;
   }

   bool useStop = isBuy ? (ask < entry) : (bid > entry);
   double mkt = isBuy ? ask : bid;
   if(MathAbs(mkt - entry) < minDist) return;

   ulong existing = FindBbPending(isBuy);
   if(existing > 0 && OrderSelect(existing))
   {
      long otype = OrderGetInteger(ORDER_TYPE);
      bool isStop = (otype == ORDER_TYPE_BUY_STOP || otype == ORDER_TYPE_SELL_STOP);
      if(isStop != useStop)
      {
         trade.OrderDelete(existing);
         existing = 0;
      }
      else
      {
         double op = OrderGetDouble(ORDER_PRICE_OPEN);
         double osl = OrderGetDouble(ORDER_SL);
         double otp = OrderGetDouble(ORDER_TP);
         if(MathAbs(op - entry) < _Point && MathAbs(osl - sl) < _Point && MathAbs(otp - tp) < _Point)
            return;
         if(trade.OrderModify(existing, entry, sl, tp, ORDER_TIME_GTC, 0))
            return;
         return;
      }
   }

   if(HasBbPosition(isBuy)) return;

   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) return;

   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lot = GetResolvedLot(ot, entry, sl);
   if(lot <= 0.0) return;

   string cmt = BbComment(isBuy);
   bool ok = false;
   if(isBuy)
      ok = useStop ? trade.BuyStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else
      ok = useStop ? trade.SellStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);

   if(ok)
      Print(cmt, " pending ", (useStop ? "Stop" : "Limit"),
            " @ ", entry, " SL=", sl, " TP=", tp, " Lot=", lot);
   else
      Print(cmt, " gagal: ", trade.ResultRetcodeDescription());
}

void ManageOneBbOuter(const bool isBuy)
{
   if(g_bbHandle == INVALID_HANDLE) return;

   double mid[1], upper[1], lower[1];
   if(CopyBuffer(g_bbHandle, 0, 0, 1, mid) != 1 || mid[0] <= 0.0) return;
   if(CopyBuffer(g_bbHandle, 1, 0, 1, upper) != 1 || upper[0] <= 0.0) return;
   if(CopyBuffer(g_bbHandle, 2, 0, 1, lower) != 1 || lower[0] <= 0.0) return;
   if(upper[0] <= mid[0] || mid[0] <= lower[0]) return;

   double entry = NormalizeDouble(isBuy ? lower[0] : upper[0], _Digits);
   double tp    = NormalizeDouble(mid[0], _Digits);
   double sl    = NormalizeDouble(2.0 * entry - tp, _Digits);

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double minDist = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   double freeze  = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_FREEZE_LEVEL) * _Point;
   if(freeze > minDist) minDist = freeze;
   if(minDist < _Point) minDist = _Point;

   if(isBuy)
   {
      if(sl >= entry || tp <= entry) return;
      if((entry - sl) < minDist || (tp - entry) < minDist) return;
   }
   else
   {
      if(sl <= entry || tp >= entry) return;
      if((sl - entry) < minDist || (entry - tp) < minDist) return;
   }

   bool useStop = isBuy ? (ask < entry) : (bid > entry);
   double mkt = isBuy ? ask : bid;
   if(MathAbs(mkt - entry) < minDist) return;

   string cmt = BbOuterComment(isBuy);
   ulong existing = FindBbPendingTag(cmt);
   if(existing > 0 && OrderSelect(existing))
   {
      long otype = OrderGetInteger(ORDER_TYPE);
      bool isStop = (otype == ORDER_TYPE_BUY_STOP || otype == ORDER_TYPE_SELL_STOP);
      if(isStop != useStop)
      {
         trade.OrderDelete(existing);
         existing = 0;
      }
      else
      {
         double op = OrderGetDouble(ORDER_PRICE_OPEN);
         double osl = OrderGetDouble(ORDER_SL);
         double otp = OrderGetDouble(ORDER_TP);
         if(MathAbs(op - entry) < _Point && MathAbs(osl - sl) < _Point && MathAbs(otp - tp) < _Point)
            return;
         if(trade.OrderModify(existing, entry, sl, tp, ORDER_TIME_GTC, 0))
            return;
         return;
      }
   }

   if(HasBbPositionTag(cmt, isBuy)) return;

   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) return;

   ENUM_ORDER_TYPE ot = isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL;
   double lot = GetResolvedLot(ot, entry, sl);
   if(lot <= 0.0) return;

   bool ok = false;
   if(isBuy)
      ok = useStop ? trade.BuyStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
   else
      ok = useStop ? trade.SellStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
                   : trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);

   if(ok)
      Print(cmt, " pending ", (useStop ? "Stop" : "Limit"),
            " @ ", entry, " SL=", sl, " TP=", tp, " (1:1) Lot=", lot);
   else
      Print(cmt, " gagal: ", trade.ResultRetcodeDescription());
}

void ManageBbBandOrders()
{
   if(IsBbBuy)    ManageOneBbSide(true);
   if(IsBbSell)   ManageOneBbSide(false);
   if(IsBbLoBuy)  ManageOneBbOuter(true);
   if(IsBbHiSell) ManageOneBbOuter(false);
}

void ManagePendingOrders()
{
   int expireSec = InpPendingExpireMinutes * 60;
   if(expireSec <= 0) return;
   datetime now = ServerNow();

   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(!OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;

      long type = OrderGetInteger(ORDER_TYPE);
      if(!IsBuyPendingType(type) && !IsSellPendingType(type)) continue;
      string cmt = OrderGetString(ORDER_COMMENT);
      if(cmt == "BB Buy" || cmt == "BB Sell" || cmt == "BB Lo Buy" || cmt == "BB Hi Sell"
         || cmt == "SMA5 Buy" || cmt == "SMA5 Sell"
         || cmt == "EMA9 Buy" || cmt == "EMA9 Sell"
         || cmt == "EMA50 Buy" || cmt == "EMA50 Sell"
         || cmt == "EMA100 Buy" || cmt == "EMA100 Sell") continue;

      datetime setup = (datetime)OrderGetInteger(ORDER_TIME_SETUP);
      if(setup <= 0 || now < setup + expireSec) continue;

      if(trade.OrderDelete(ticket))
         Print("Pending dibatalkan (tidak kejemput ", InpPendingExpireMinutes, " menit): ticket ", ticket, " ", EnumToString((ENUM_ORDER_TYPE)type));
      else
         Print("Gagal batal pending ticket ", ticket, ". Error: ", GetLastError());
   }
}

bool IsTradingBlocked(string &reason, const int extraPositions = 0)
{
   EnsureDayState();
   CheckHardDailyStop();

   if(InpHardDailyStop && IsHardStopActive())
   {
      reason = "Hard Daily Stop aktif sampai 00:00 server";
      return true;
   }

   if(IsLossCooldownActive(reason))
      return true;

   if(WouldExceedDailyPositionLimit(extraPositions, reason))
      return true;
   return false;
}

void ApplyLotModeUI()
{
   if(ObjectFind(0, PREF+"BtnLotMode") < 0) return;

   if(IsAutoLot)
   {
      ObjectSetString(0, PREF+"BtnLotMode", OBJPROP_TEXT, "Risk %");
      ObjectSetInteger(0, PREF+"BtnLotMode", OBJPROP_BGCOLOR, clrDarkGreen);
      double riskVal = (g_lastRiskPct > 0.0) ? g_lastRiskPct : 0.12;
      ObjectSetString(0, PREF+"InpLot", OBJPROP_TEXT, DoubleToString(riskVal, 2));
      if(ObjectFind(0, PREF+"Line_Floor") < 0 && ObjectFind(0, PREF+"LblCalcLot") >= 0)
         ObjectSetString(0, PREF+"LblCalcLot", OBJPROP_TEXT, "Lot setup: (draw line)");
   }
   else
   {
      ObjectSetString(0, PREF+"BtnLotMode", OBJPROP_TEXT, "Lot");
      ObjectSetInteger(0, PREF+"BtnLotMode", OBJPROP_BGCOLOR, clrDarkSlateGray);
      double lotVal = (g_lastManualLot > 0.0) ? g_lastManualLot : 0.05;
      ObjectSetString(0, PREF+"InpLot", OBJPROP_TEXT, DoubleToString(lotVal, 2));
      if(ObjectFind(0, PREF+"LblCalcLot") >= 0)
         ObjectSetString(0, PREF+"LblCalcLot", OBJPROP_TEXT, "");
   }
}

void CreateCalcLotLabel()
{
   string name = PREF + "LblCalcLot";
   if(ObjectFind(0, name) >= 0)
      ObjectDelete(0, name);

   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10 + PANEL_W / 2);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, g_yLot);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrOrange);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 11);
   ObjectSetString(0, name, OBJPROP_TEXT, IsAutoLot ? "Lot setup: (draw line)" : "");
}

double CalcRiskUSD(ENUM_ORDER_TYPE orderType, double entry, double sl, double lot, int layers)
{
   if(lot <= 0.0 || layers < 1 || entry <= 0.0 || sl <= 0.0 || MathAbs(entry - sl) <= 0.0)
      return 0.0;

   double profit = 0.0;
   if(OrderCalcProfit(orderType, _Symbol, 1.0, entry, sl, profit))
      return MathAbs(profit) * lot * (double)layers;

   double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   if(tickSize <= 0.0 || tickVal <= 0.0) return 0.0;
   return MathAbs(entry - sl) * lot * (double)layers * tickVal / tickSize;
}

void UpdateLotRiskDisplay(double bEntry, double bSL, double sEntry, double sSL)
{
   double buyRiskUSD  = CalcSetupRiskUSD(ORDER_TYPE_BUY, bEntry, bSL);
   double sellRiskUSD = CalcSetupRiskUSD(ORDER_TYPE_SELL, sEntry, sSL);

   if(ObjectFind(0, PREF+"Buy_Risk") >= 0)
      ObjectSetString(0, PREF+"Buy_Risk", OBJPROP_TEXT, DoubleToString(buyRiskUSD, 2));
   if(ObjectFind(0, PREF+"Sell_Risk") >= 0)
      ObjectSetString(0, PREF+"Sell_Risk", OBJPROP_TEXT, DoubleToString(sellRiskUSD, 2));

   string name = PREF + "LblCalcLot";
   if(ObjectFind(0, name) < 0)
      CreateCalcLotLabel();

   string calcText = "";
   if(IsAutoLot)
      calcText = "Lot setup: B " + FormatLayerLots(ORDER_TYPE_BUY, bEntry, bSL)
               + " / S " + FormatLayerLots(ORDER_TYPE_SELL, sEntry, sSL);

   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10 + PANEL_W / 2);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, IsDashboardVisible ? g_yLot : UI_OFFSCREEN);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrOrange);
   ObjectSetInteger(0, name, OBJPROP_ZORDER, 11);
   ObjectSetString(0, name, OBJPROP_TEXT, calcText);
}

bool PriceInDrawArea(double price)
{
   if(!DrawingLinesActive()) return false;
   double pFloor = ObjectGetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE);
   double pCeiling = ObjectGetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE);
   double lo = MathMin(pFloor, pCeiling);
   double hi = MathMax(pFloor, pCeiling);
   return (price >= lo && price <= hi);
}

double PipSize()
{
   if(InpPipSize > 0.0) return InpPipSize;
   double pip = (_Digits == 3 || _Digits == 5) ? _Point * 10 : _Point;
   return (pip > 0.0) ? pip : 0.1;
}

// Range Floor-Ceiling harus berada di antara batas minimal dan maksimal
bool RangeAllowsEntry(string &reason)
{
   double range = MathAbs(GetDrawnLinePrice(PREF+"Line_Ceiling") - GetDrawnLinePrice(PREF+"Line_Floor"));
   double pips = NormalizeDouble(range / PipSize(), 1);
   string detail = " (selisih harga " + DoubleToString(range, _Digits)
                 + ", 1 pip = " + DoubleToString(PipSize(), _Digits) + ")";

   if(InpMinRangePips > 0.0 && pips < InpMinRangePips)
   {
      reason = "range " + DoubleToString(pips, 1) + " pips terlalu kecil, minimal "
             + DoubleToString(InpMinRangePips, 1) + " pips" + detail;
      return false;
   }
   if(InpMaxRangePips > 0.0 && pips > InpMaxRangePips)
   {
      reason = "range " + DoubleToString(pips, 1) + " pips terlalu besar, maksimal "
             + DoubleToString(InpMaxRangePips, 1) + " pips" + detail;
      return false;
   }
   return true;
}

void PlaceBuyOrder() {
   if(!DrawingLinesActive()) {
      Print("Buy Order: drawing line belum aktif. Klik Draw Line dulu.");
      return;
   }
   string blockReason = "";
   int layers = GetLayerCount();
   if(IsTradingBlocked(blockReason, layers)) {
      NotifyBlocked("Buy Order", blockReason);
      return;
   }
   if(!EmaFilterAllowsEntry(true, blockReason)) {
      NotifyBlocked("Buy Order", blockReason);
      return;
   }
   if(!RangeAllowsEntry(blockReason)) {
      NotifyBlocked("Buy Order", blockReason);
      return;
   }
   CalculateAndDrawAll();

   double proximal = GetInputValue("Buy_Entry");
   double sl = GetInputValue("Buy_Stoploss");
   double entry = NormalizeDouble(proximal + GetSpreadPrice() * 2.0, _Digits);
   if(proximal == 0.0) {
      Print("Buy Order: Entry masih 0. Klik Draw Line / geser Floor-Ceiling dulu.");
      return;
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool inArea = PriceInDrawArea(ask);
   bool useStop = inArea;

   if(entry == ask) {
      Print("Buy Order: entry sama dengan Ask, tidak bisa pending. Pakai Buy Now.");
      return;
   }
   if(useStop && entry < ask) {
      Print("Buy Order: di dalam area tapi entry < Ask, memakai Limit.");
      useStop = false;
   }
   if(!useStop && entry > ask) {
      Print("Buy Order: di luar area tapi entry > Ask, memakai Stop.");
      useStop = true;
   }

   sl = NormalizeDouble(sl, _Digits);
   string kind = useStop ? "Stop" : "Limit";
   Print("Buy ", kind, " setup: ", layers, " order split ",
         DoubleToString(InpSplitLot1, 0), "/", DoubleToString(InpSplitLot2, 0), "/", DoubleToString(InpSplitLot3, 0),
         " lots ", FormatLayerLots(ORDER_TYPE_BUY, entry, sl),
         IsAutoLot ? " (risk per setup)" : " (manual)",
         inArea ? " [in area]" : " [out area]");

   int placed = 0;
   for(int i = 0; i < layers; i++) {
      double lot = GetLayerLot(ORDER_TYPE_BUY, entry, sl, i);
      if(lot <= 0.0) {
         Print("Buy ", kind, " layer ", i + 1, " lot 0, dilewati.");
         continue;
      }
      double tp = NormalizeDouble(BuyTPByLayer(TpIndexForLayer(i), entry, sl), _Digits);
      tp = ClipTpToOppositeZone(true, entry, tp);
      string cmt = "Buy " + kind + " L" + IntegerToString(i + 1);
      bool ok = useStop
         ? trade.BuyStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
         : trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
      if(!ok)
         Print("Buy ", kind, " layer ", i + 1, " gagal. Error: ", GetLastError());
      else
         placed++;
   }
   if(placed > 0)
      Print("Buy ", kind, " terpasang: ", placed, " order. Posisi dibuka hari ini: ",
            CountPositionsOpenedToday(), "/", InpMaxTradesPerDay);
}

void PlaceSellOrder() {
   if(!DrawingLinesActive()) {
      Print("Sell Order: drawing line belum aktif. Klik Draw Line dulu.");
      return;
   }
   string blockReason = "";
   int layers = GetLayerCount();
   if(IsTradingBlocked(blockReason, layers)) {
      NotifyBlocked("Sell Order", blockReason);
      return;
   }
   if(!EmaFilterAllowsEntry(false, blockReason)) {
      NotifyBlocked("Sell Order", blockReason);
      return;
   }
   if(!RangeAllowsEntry(blockReason)) {
      NotifyBlocked("Sell Order", blockReason);
      return;
   }
   CalculateAndDrawAll();

   double proximal = GetInputValue("Sell_Entry");
   double sl = GetInputValue("Sell_Stoploss");
   double entry = NormalizeDouble(proximal - GetSpreadPrice() * 2.0, _Digits);
   if(proximal == 0.0) {
      Print("Sell Order: Entry masih 0. Klik Draw Line / geser Floor-Ceiling dulu.");
      return;
   }

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool inArea = PriceInDrawArea(bid);
   bool useStop = inArea;

   if(entry == bid) {
      Print("Sell Order: entry sama dengan Bid, tidak bisa pending. Pakai Sell Now.");
      return;
   }
   if(useStop && entry > bid) {
      Print("Sell Order: di dalam area tapi entry > Bid, memakai Limit.");
      useStop = false;
   }
   if(!useStop && entry < bid) {
      Print("Sell Order: di luar area tapi entry < Bid, memakai Stop.");
      useStop = true;
   }

   sl = NormalizeDouble(sl, _Digits);
   string kind = useStop ? "Stop" : "Limit";
   Print("Sell ", kind, " setup: ", layers, " order split ",
         DoubleToString(InpSplitLot1, 0), "/", DoubleToString(InpSplitLot2, 0), "/", DoubleToString(InpSplitLot3, 0),
         " lots ", FormatLayerLots(ORDER_TYPE_SELL, entry, sl),
         IsAutoLot ? " (risk per setup)" : " (manual)",
         inArea ? " [in area]" : " [out area]");

   int placed = 0;
   for(int i = 0; i < layers; i++) {
      double lot = GetLayerLot(ORDER_TYPE_SELL, entry, sl, i);
      if(lot <= 0.0) {
         Print("Sell ", kind, " layer ", i + 1, " lot 0, dilewati.");
         continue;
      }
      double tp = NormalizeDouble(SellTPByLayer(TpIndexForLayer(i), entry, sl), _Digits);
      tp = ClipTpToOppositeZone(false, entry, tp);
      string cmt = "Sell " + kind + " L" + IntegerToString(i + 1);
      bool ok = useStop
         ? trade.SellStop(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt)
         : trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_GTC, 0, cmt);
      if(!ok)
         Print("Sell ", kind, " layer ", i + 1, " gagal. Error: ", GetLastError());
      else
         placed++;
   }
   if(placed > 0)
      Print("Sell ", kind, " terpasang: ", placed, " order. Posisi dibuka hari ini: ",
            CountPositionsOpenedToday(), "/", InpMaxTradesPerDay);
}

bool DrawingLinesActive()
{
   return (ObjectFind(0, PREF+"Line_Floor") >= 0 && ObjectFind(0, PREF+"Line_Ceiling") >= 0);
}

double GetDrawnLinePrice(string name)
{
   if(ObjectFind(0, name) < 0) return 0.0;
   return ObjectGetDouble(0, name, OBJPROP_PRICE);
}

void PlaceBuyNow() {
   if(!DrawingLinesActive()) {
      Print("Buy Now: drawing line belum aktif. Klik Draw Line dulu.");
      return;
   }
   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) {
      NotifyBlocked("Buy Now", blockReason);
      return;
   }
   if(!EmaFilterAllowsEntry(true, blockReason)) {
      NotifyBlocked("Buy Now", blockReason);
      return;
   }
   if(!RangeAllowsEntry(blockReason)) {
      NotifyBlocked("Buy Now", blockReason);
      return;
   }

   CalculateAndDrawAll();

   double entry = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double sl = GetInputValue("Buy_Stoploss");
   int tpNum = (g_tpMode == TPMODE_TP3) ? 3 : 2;
   double tp = GetDrawnLinePrice(PREF+"Calc_B_TP" + IntegerToString(tpNum));
   tp = ClipTpToOppositeZone(true, entry, tp);

   if(sl <= 0.0 || sl >= entry || tp <= entry) {
      Print("Buy Now: butuh SL < Entry < TP2. SL=", sl, " Entry=", entry, " TP=", tp);
      return;
   }

   double lot = GetResolvedLot(ORDER_TYPE_BUY, entry, sl);
   if(lot <= 0) {
      Print("Lot size is zero or negative, cannot execute Buy trade.");
      return;
   }

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);
   if(trade.Buy(lot, _Symbol, 0, sl, tp, "BuyNow"))
      Print("Buy Now: Lot=", lot, ", SL=", sl, ", TP", tpNum, "=", tp,
            " | posisi hari ini ", CountPositionsOpenedToday(), "/", InpMaxTradesPerDay);
   else
      Print("Failed to execute Buy order. Error: ", GetLastError());
}

void PlaceSellNow() {
   if(!DrawingLinesActive()) {
      Print("Sell Now: drawing line belum aktif. Klik Draw Line dulu.");
      return;
   }
   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) {
      NotifyBlocked("Sell Now", blockReason);
      return;
   }
   if(!EmaFilterAllowsEntry(false, blockReason)) {
      NotifyBlocked("Sell Now", blockReason);
      return;
   }
   if(!RangeAllowsEntry(blockReason)) {
      NotifyBlocked("Sell Now", blockReason);
      return;
   }

   CalculateAndDrawAll();

   double entry = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = GetInputValue("Sell_Stoploss");
   int tpNum = (g_tpMode == TPMODE_TP3) ? 3 : 2;
   double tp = GetDrawnLinePrice(PREF+"Calc_S_TP" + IntegerToString(tpNum));
   tp = ClipTpToOppositeZone(false, entry, tp);

   if(sl <= entry || tp >= entry || tp <= 0.0) {
      Print("Sell Now: butuh TP2 < Entry < SL. SL=", sl, " Entry=", entry, " TP=", tp);
      return;
   }

   double lot = GetResolvedLot(ORDER_TYPE_SELL, entry, sl);
   if(lot <= 0) {
      Print("Lot size is zero or negative, cannot execute Sell trade.");
      return;
   }

   sl = NormalizeDouble(sl, _Digits);
   tp = NormalizeDouble(tp, _Digits);
   if(trade.Sell(lot, _Symbol, 0, sl, tp, "SellNow"))
      Print("Sell Now: Lot=", lot, ", SL=", sl, ", TP", tpNum, "=", tp,
            " | posisi hari ini ", CountPositionsOpenedToday(), "/", InpMaxTradesPerDay);
   else
      Print("Failed to execute Sell order. Error: ", GetLastError());
}

// --- Layout ---
void CalculateAndDrawAll() {
   if(ObjectFind(0, PREF+"Line_Floor") < 0 || ObjectFind(0, PREF+"Line_Ceiling") < 0) return;
   double pFloor = ObjectGetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE); 
   double pCeiling = ObjectGetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE);
   double range = MathAbs(pCeiling - pFloor);
   double buffer = 0.4 * range;
   double spreadBuf = GetSpreadPrice() * 2.0;
   double bEntry = pCeiling;
   double bEntry1 = bEntry + spreadBuf;
   double bSL = pFloor - buffer;
   double bRisk = bEntry1 - bSL;
   double sEntry = pFloor;
   double sEntry1 = sEntry - spreadBuf;
   double sSL = pCeiling + buffer;
   double sRisk = sSL - sEntry1;
   
   ObjectsDeleteAll(0, PREF+"Calc_");
   UpdateLine(PREF+"Calc_B_SL", bSL, clrBlue);
   UpdateLine(PREF+"Calc_S_SL", sSL, clrRed); 

   UpdateLine(PREF+"Calc_B_TP1", bEntry1 + bRisk, clrGreen);
   UpdateLine(PREF+"Calc_B_TP2", bEntry1 + (2 * bRisk), clrGreen);
   UpdateLine(PREF+"Calc_B_TP3", bEntry1 + (3 * bRisk), clrGreen);
   UpdateLine(PREF+"Calc_B_TP4", bEntry1 + (4 * bRisk), clrGreen);
   UpdateLine(PREF+"Calc_B_TP5", bEntry1 + (5 * bRisk), clrGreen);
   UpdateLine(PREF+"Calc_S_TP1", sEntry1 - sRisk, clrGreen);
   UpdateLine(PREF+"Calc_S_TP2", sEntry1 - (2 * sRisk), clrGreen);
   UpdateLine(PREF+"Calc_S_TP3", sEntry1 - (3 * sRisk), clrGreen);
   UpdateLine(PREF+"Calc_S_TP4", sEntry1 - (4 * sRisk), clrGreen);
   UpdateLine(PREF+"Calc_S_TP5", sEntry1 - (5 * sRisk), clrGreen);
   
   UpdateInput("Buy_Floor", pFloor); UpdateInput("Buy_Entry", bEntry); UpdateInput("Buy_Stoploss", bSL); 
   UpdateInput("Buy_TP1", bEntry1 + bRisk);
   UpdateInput("Buy_TP2", bEntry1 + (2 * bRisk));
   UpdateInput("Buy_TP3", bEntry1 + (3 * bRisk));
   UpdateInput("Sell_Ceiling", pCeiling); UpdateInput("Sell_Entry", sEntry); UpdateInput("Sell_Stoploss", sSL); 
   UpdateInput("Sell_TP1", sEntry1 - sRisk);
   UpdateInput("Sell_TP2", sEntry1 - (2 * sRisk));
   UpdateInput("Sell_TP3", sEntry1 - (3 * sRisk));

   // Kalkulasi ukuran pips dinamis
   double pipSize = PipSize();

   // 2. Hitung Nilai Pips
   double buyPips = 0.0;
   if(pFloor > 0 && bEntry > 0) buyPips = MathAbs(pFloor - bEntry) / pipSize;

   double sellPips = 0.0;
   if(pCeiling > 0 && sEntry > 0) sellPips = MathAbs(pCeiling - sEntry) / pipSize;
   
   UpdateInput("Buy_Area", buyPips);
   UpdateInput("Sell_Area", sellPips);

   UpdateLotRiskDisplay(bEntry1, bSL, sEntry1, sSL);
}

void InitLayout()
{
   HEADER_Y = MathMax(0, InpHeaderY);
   g_hdrH = 32;
   g_btnH = MathMax(20, InpBtnH);
   g_fieldGap = MathMax(18, InpFieldGap);
   g_editH = MathMin(22, g_fieldGap - 2);
   if(g_editH < 18) g_editH = 18;
   UI_Y = HEADER_Y + g_hdrH + 2;

   g_yLayers = UI_Y + 6;
   g_yLot    = g_yLayers + 24;
   g_yDraw   = g_yLot + 16;
   g_yFields = g_yDraw + g_btnH + 6;
   g_yMode   = g_yFields + 8 * g_fieldGap + 4;
   g_yCutLoss = g_yMode + g_btnH + 3;
   g_yBuy    = g_yCutLoss + g_btnH + 3;
   g_yDel    = g_yBuy + g_btnH + 3;
   g_yCloseP = g_yDel + g_btnH + 3;
   g_yCloseO = g_yCloseP + g_btnH + 3;
   g_yNow    = g_yCloseO + g_btnH + 3;
   g_yAuto1  = g_yNow + g_btnH + 3;
   g_yAuto2  = g_yAuto1 + g_btnH + 3;
   g_ySma35  = g_yAuto2 + g_btnH + 3;
   g_yBb     = g_ySma35 + g_btnH + 3;
   g_yBbOuter = g_yBb + g_btnH + 3;
   g_yEmaLevel = g_yBbOuter + g_btnH + 3;
   g_yReset  = g_yEmaLevel + g_btnH + 3;
   PANEL_H   = (g_yReset - UI_Y) + g_btnH + 8;
}

void CreateDashboard() {
   CreateObject("HdrPanel", OBJ_RECTANGLE_LABEL, 0, 10, HEADER_Y, PANEL_W, g_hdrH, clrBlack);
   ObjectSetInteger(0, PREF+"HdrPanel", OBJPROP_BGCOLOR, clrDarkSlateGray);
   CreateButton("Hide", 15, HEADER_Y + 4, 90, 24, "Hide [H]", clrGray, clrWhite);
   CreateButton("HideQuote", 110, HEADER_Y + 4, 115, 24, "Show Q [U]", clrGray, clrWhite);
   CreateLabel("Title", (PANEL_W / 2) + 20, HEADER_Y + 2, "SND Quick Retest", clrWhite);
   CreateObject("Panel", OBJ_RECTANGLE_LABEL, 0, 10, UI_Y, PANEL_W, PANEL_H, clrDarkSlateGray);
   
   CreateLabel("LblLayers", 20, g_yLayers, "Layers", clrOrange);
   CreateEdit("InpLayers", 130, g_yLayers + 2, 100, g_editH, "1");
   CreateButton("BtnLotMode", 260, g_yLayers, 100, g_editH + 2, "Lot", clrDarkSlateGray, clrOrange);
   CreateEdit("InpLot", 370, g_yLayers + 2, 100, g_editH, "0.12");
   CreateCalcLotLabel();
   ApplyLotModeUI();
   
   CreateButton("BtnDraw", 20, g_yDraw, 230, g_btnH, "Draw Line [D]", clrPurple, clrWhite);
   CreateButton("BtnScanSD", 270, g_yDraw, 230, g_btnH, "Scan S&D [A]", clrDarkGreen, clrWhite);
   
   string bL[]={"Floor","Entry","Stoploss","TP1","TP2","TP3","Area","Risk"}; 
   string sL[]={"Ceiling","Entry","Stoploss","TP1","TP2","TP3","Area","Risk"};
   for(int i=0; i<8; i++) {
      int fy = g_yFields + (i * g_fieldGap);
      CreateLabel("LB_"+bL[i], 20, fy, bL[i], clrOrange);
      CreateEdit("Buy_"+bL[i], 130, fy + 2, 110, g_editH, "0.00");
      CreateLabel("LS_"+sL[i], 270, fy, sL[i], clrOrange);
      CreateEdit("Sell_"+sL[i], 370, fy + 2, 110, g_editH, "0.00");
   }
   CreateButton("BtnTpMode", 20, g_yMode, 230, g_btnH, "TP [T]", clrTeal, clrWhite);
   CreateButton("BtnCutProfit", 270, g_yMode, 230, g_btnH, "Cut Profit: OFF [C]", clrGray, clrWhite);
   CreateButton("BtnCutLoss", 20, g_yCutLoss, PANEL_W-40, g_btnH, "CutLoss: SMA 5 [L]", clrFireBrick, clrWhite);
   ApplyTpModeUI();
   ApplyCutProfitUI();
   ApplyCutLossUI();
   CreateButton("BtnBuyL", 20, g_yBuy, 230, g_btnH, "Buy Order [B]", clrBlue, clrWhite);
   CreateButton("BtnSellL", 270, g_yBuy, 230, g_btnH, "Sell Order [S]", clrOrange, clrWhite);
   CreateButton("DelBuy", 20, g_yDel, 230, g_btnH, "Del Buy [Q]", clrBlue, clrWhite);
   CreateButton("DelSell", 270, g_yDel, 230, g_btnH, "Del Sell [W]", clrBrown, clrWhite);
   CreateButton("ClosePos", 20, g_yCloseP, PANEL_W-40, g_btnH, "Close Positions [P]", clrDarkRed, clrWhite);
   CreateButton("CloseOrd", 20, g_yCloseO, PANEL_W-40, g_btnH, "Close All Orders [O]", clrMaroon, clrWhite);
   CreateButton("BuyNow", 20, g_yNow, 230, g_btnH, "Buy Now [N]", clrDodgerBlue, clrWhite);
   CreateButton("SellNow", 270, g_yNow, 230, g_btnH, "Sell Now [M]", clrOrangeRed, clrWhite);
   CreateButton("BtnAutoRBR", 20, g_yAuto1, 230, g_btnH, "RBR: OFF [1]", clrGray, clrBlack);
   CreateButton("BtnAutoDBD", 270, g_yAuto1, 230, g_btnH, "DBD: OFF [2]", clrGray, clrBlack);
   CreateButton("BtnAutoDBR", 20, g_yAuto2, 230, g_btnH, "DBR: OFF [3]", clrGray, clrBlack);
   CreateButton("BtnAutoRBD", 270, g_yAuto2, 230, g_btnH, "RBD: OFF [4]", clrGray, clrBlack);
   CreateButton("BtnSma35", 20, g_ySma35, 230, g_btnH, "SMA 5: OFF [5]", clrGray, clrBlack);
   CreateButton("BtnEma9", 270, g_ySma35, 230, g_btnH, "EMA 9: OFF [G]", clrGray, clrBlack);
   CreateButton("BtnBbBuy", 20, g_yBb, 230, g_btnH, "BB Buy: OFF [6]", clrGray, clrBlack);
   CreateButton("BtnBbSell", 270, g_yBb, 230, g_btnH, "BB Sell: OFF [7]", clrGray, clrBlack);
   CreateButton("BtnBbLoBuy", 20, g_yBbOuter, 230, g_btnH, "BB Lo Buy: OFF [8]", clrGray, clrBlack);
   CreateButton("BtnBbHiSell", 270, g_yBbOuter, 230, g_btnH, "BB Hi Sell: OFF [9]", clrGray, clrBlack);
   CreateButton("BtnEma50", 20, g_yEmaLevel, 230, g_btnH, "EMA 50: OFF [E]", clrGray, clrBlack);
   CreateButton("BtnEma100", 270, g_yEmaLevel, 230, g_btnH, "EMA 100: OFF [F]", clrGray, clrBlack);
   CreateButton("Reset", 20, g_yReset, PANEL_W-40, g_btnH, "Reset [R]", clrGray, clrBlack);
   ApplyAllAutoUI();
   ApplySma35UI();
   ApplyEmaLevelUI();
   ApplyBbBandUI();
   ObjectSetInteger(0, PREF+"BtnLotMode", OBJPROP_ZORDER, 10);

   // Tambahkan ini di setiap fungsi pembuatan tombol/label dashboard Anda
   ObjectSetInteger(0, "BtnBuyL", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "BtnSellL", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "DelBuy", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "DelSell", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "ClosePos", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "CloseOrd", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "BuyNow", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "SellNow", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, PREF+"BtnAutoRBR", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnAutoDBD", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnAutoDBR", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnAutoRBD", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnSma35", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnEma9", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnBbBuy", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnBbSell", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnBbLoBuy", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnBbHiSell", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnEma50", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"BtnEma100", OBJPROP_ZORDER, 10);
   ObjectSetInteger(0, PREF+"Reset", OBJPROP_ZORDER, 10);


}

void CreateDrawingLines() { 
   double p=SymbolInfoDouble(_Symbol, SYMBOL_BID); 
   ObjectCreate(0, PREF+"Line_Floor", OBJ_HLINE, 0, 0, p-200*_Point); 
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_SELECTABLE, true); 
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_SELECTED, true);
   
   ObjectCreate(0, PREF+"Line_Ceiling", OBJ_HLINE, 0, 0, p+200*_Point); 
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_SELECTABLE, true); 
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_SELECTED, true);
}

double GetInputValue(string name) { return StringToDouble(ObjectGetString(0, PREF+name, OBJPROP_TEXT)); }
void UpdateLine(string name, double price, color clr) { if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_HLINE, 0, 0, price); ObjectSetDouble(0, name, OBJPROP_PRICE, price); ObjectSetInteger(0, name, OBJPROP_COLOR, clr); ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT); }
void UpdateInput(string name, double price) { ObjectSetString(0, PREF+name, OBJPROP_TEXT, DoubleToString(price, _Digits)); }
void CreateObject(string name, ENUM_OBJECT type, int win, int x, int y, int w, int h, color clr) { ObjectCreate(0, PREF+name, type, win, 0, 0); ObjectSetInteger(0, PREF+name, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, PREF+name, OBJPROP_YDISTANCE, y); ObjectSetInteger(0, PREF+name, OBJPROP_XSIZE, w); ObjectSetInteger(0, PREF+name, OBJPROP_YSIZE, h); }
void CreateLabel(string name, int x, int y, string text, color clr) { CreateObject(name, OBJ_LABEL, 0, x, y, 0, 0, clr); ObjectSetString(0, PREF+name, OBJPROP_TEXT, text); }
void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr) { CreateObject(name, OBJ_BUTTON, 0, x, y, w, h, bg); ObjectSetString(0, PREF+name, OBJPROP_TEXT, text); ObjectSetInteger(0, PREF+name, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, PREF+name, OBJPROP_COLOR, txtClr); ObjectSetInteger(0, PREF+name, OBJPROP_FONTSIZE, 9); ObjectSetString(0, PREF+name, OBJPROP_FONT, "Arial"); }
void CreateEdit(string name, int x, int y, int w, int h, string val) { CreateObject(name, OBJ_EDIT, 0, x, y, w, h, clrWhite); ObjectSetString(0, PREF+name, OBJPROP_TEXT, val); }
void DelPO(ENUM_ORDER_TYPE type) { for(int i=OrdersTotal()-1; i>=0; i--) { ulong t=OrderGetTicket(i); if(OrderSelect(t) && OrderGetString(ORDER_SYMBOL)==_Symbol && OrderGetInteger(ORDER_TYPE)==type) trade.OrderDelete(t); } }
void CloseAllPositions() {
   for(int i=PositionsTotal()-1; i>=0; i--) {
      ulong t=PositionGetTicket(i);
      if(!PositionSelectByTicket(t)) continue;
      if(PositionGetString(POSITION_SYMBOL)!=_Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC)!=InpMagicNumber) continue;
      trade.PositionClose(t);
   }
}
void CloseAllOrders() {
   for(int i=OrdersTotal()-1; i>=0; i--) {
      ulong t=OrderGetTicket(i);
      if(!OrderSelect(t)) continue;
      if(OrderGetString(ORDER_SYMBOL)!=_Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC)!=InpMagicNumber) continue;
      trade.OrderDelete(t);
   }
}

int GetInitialY(string name) {
   if(name == PREF+"HdrPanel") return HEADER_Y;
   if(name == PREF+"Hide") return HEADER_Y + 4;
   if(name == PREF+"HideQuote") return HEADER_Y + 4;
   if(name == PREF+"Title") return HEADER_Y + 2;
   if(name == PREF+"Live_Clock") return 50;
   if(name == PREF+"HardStop") return 25;
   if(name == PREF+"Skor1") return 75;
   if(name == PREF+"Skor2") return 100;
   if(name == PREF+"Quote1") return 125;
   if(name == PREF+"Quote2") return 150;
   if(name == PREF+"Panel") return UI_Y;
   if(name == PREF+"LblLayers" || name == PREF+"InpLayers" || name == PREF+"BtnLotMode" || name == PREF+"InpLot") return g_yLayers;
   if(name == PREF+"LblCalcLot") return g_yLot;
   if(name == PREF+"BtnDraw" || name == PREF+"BtnScanSD") return g_yDraw;
   
   string bL[]={"Floor","Entry","Stoploss","TP1","TP2","TP3","Area","Risk"};
   string sL[]={"Ceiling","Entry","Stoploss","TP1","TP2","TP3","Area","Risk"};
   for(int i=0; i<8; i++) {
      int fy = g_yFields + (i * g_fieldGap);
      if(name == PREF+"LB_"+bL[i] || name == PREF+"Buy_"+bL[i]) return fy;
      if(name == PREF+"LS_"+sL[i] || name == PREF+"Sell_"+sL[i]) return fy;
   }
   
   if(name == PREF+"BtnTpMode" || name == PREF+"BtnCutProfit") return g_yMode;
   if(name == PREF+"BtnCutLoss") return g_yCutLoss;
   if(name == PREF+"BtnBuyL" || name == PREF+"BtnSellL") return g_yBuy;
   if(name == PREF+"DelBuy" || name == PREF+"DelSell") return g_yDel;
   if(name == PREF+"ClosePos") return g_yCloseP;
   if(name == PREF+"CloseOrd") return g_yCloseO;
   if(name == PREF+"BuyNow" || name == PREF+"SellNow") return g_yNow;
   if(name == PREF+"BtnAutoRBR" || name == PREF+"BtnAutoDBD") return g_yAuto1;
   if(name == PREF+"BtnAutoDBR" || name == PREF+"BtnAutoRBD") return g_yAuto2;
   if(name == PREF+"BtnSma35" || name == PREF+"BtnEma9") return g_ySma35;
   if(name == PREF+"BtnBbBuy" || name == PREF+"BtnBbSell") return g_yBb;
   if(name == PREF+"BtnBbLoBuy" || name == PREF+"BtnBbHiSell") return g_yBbOuter;
   if(name == PREF+"BtnEma50" || name == PREF+"BtnEma100") return g_yEmaLevel;
   if(name == PREF+"Reset") return g_yReset;
   return UI_Y;
}