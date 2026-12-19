//+------------------------------------------------------------------+
//|                                      Pivot_And_Control_System.mq5|
//|                                  Copyright 2026, User            |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "Pivot and Control System"
#property strict
#include <Trade\Trade.mqh> 

// Pilihan cut profit (hanya satu yang aktif)
enum ENUM_CUTPROFIT_MODE
{
   CUTPROFIT_OFF, // OFF
   CUTPROFIT_SND, // S&D lawan
   CUTPROFIT_EMA  // Sentuh EMA
};

//--- Input Parameters
input double InpBasingRatio    = 0.50; // Rasio maksimal body candle untuk Base
input double InpImpulsiveRatio = 0.55; // Rasio minimal body candle untuk Leg In/Out
input int    InpMaxBase     = 6;    // Maksimal candle base berurutan
input bool   InpShowRBR     = true;  // Tampilkan Rally Base Rally
input bool   InpShowDBD     = true;  // Tampilkan Drop Base Drop
input bool   InpShowDBR     = true;  // Tampilkan Drop Base Rally
input bool   InpShowRBD     = true;  // Tampilkan Rally Base Drop
input int InpMaxZones = 10; // Maksimal zona yang ditampilkan

input group "--- PENANDA PIVOT ---"
input bool  InpShowPivot = true;     // Tampilkan bullet pivot
input int   InpPivotLeftBars = 5;    // Titik terendah/tertinggi dibanding N candle sebelumnya
input int   InpPivotScanBars = 500;  // Jumlah candle yang diperiksa
input int   InpPivotSize = 1;        // Ukuran bullet pivot (1 = paling kecil, 5 = besar)
input color InpPivotBuyColor = clrBlue;  // Warna pivot buy
input color InpPivotSellColor = clrRed;  // Warna pivot sell

input group "--- RISK & TRANSMISSION ---"
input double InpRiskPercent = 1.0; // Risk % dari balance per klik order (nilai awal)
input string InpLotRatio    = "1,1,1,2,2"; // Rasio lot per layer, L1 = proximal (nilai awal)
input int    InpMaxTradesPerDay = 24;      // Max trades per hari (dari history, 0 = OFF)
input bool   InpHardDailyStop = false;     // Hard Daily Stop (close semua + disable)
input double InpMaxDailyLossPercent = 2.0; // Hard stop jika Daily PnL+floating <= -%
input int    InpLossStreakLimit = 2;       // Jumlah loss berurutan pemicu jeda (0 = OFF)
input int    InpLossCooldownMinutes = 15;  // Lama jeda setelah loss berurutan (menit)
input int    InpLossGroupSeconds = 5;      // Close dalam X detik = 1 hasil (0 = per posisi)
input bool   InpUseStopLoss = true;        // Aktifkan Stop Loss (25% range di luar Floor/Ceiling)
input bool   InpUseCutLoss = true;         // Aktifkan CutLoss (8% range di luar Floor/Ceiling)
input ulong InpMagicNumber = 6060; // Magic Number (Harus beda tiap chart)
input ENUM_CUTPROFIT_MODE InpCutProfitMode = CUTPROFIT_OFF; // Mode cut profit (nilai awal tombol)
input int   InpEmaPeriod = 20; // Periode EMA untuk cut profit
input bool  InpTpAtOppositeEntry = false; // TP Pending di Entry opposite (nilai awal tombol)


#define BLOCK_WARNING "Kecilkan Resiko, Wajib Ikut Trading Rules"

CTrade trade;
datetime g_alertedCooldownUntil = 0;
string   g_blockReason = "";
datetime g_blockShowUntil = 0;
// Di bagian atas (ubah variabel global menjadi tanpa nilai instan dahulu)
string PREF;
string ZONE_PREF;

bool IsDashboardVisible = true;
bool IsQuoteVisible = true;
bool IsSDScanning = false;
ENUM_CUTPROFIT_MODE CutProfitMode = CUTPROFIT_OFF; // Diatur lewat tombol dashboard
int    EmaHandle = INVALID_HANDLE;
double EmaPrevDiff = 0.0; // Selisih Bid - EMA pada tick sebelumnya
bool   EmaHasPrev = false;
bool TpAtOppositeEntry = false; // false = TP garis tengah, true = TP entry opposite
int UI_Y = 100;      
int HEADER_Y = 50;   
int PANEL_W = 500;   
int PANEL_H = 750;   
int UI_OFFSCREEN = -2000; 

// --- Function Declarations ---
void CreateDashboard();
void CreateDrawingLines();
void CalculateAndDrawAll();
void ScanSD();
bool IsImpulsive(int index);
bool IsBasing(int index);
void UpdateLine(string name, double price, color clr);
void UpdateInput(string name, double price);
double GetInputValue(string name);
void PlaceBuyPending();
void PlaceSellPending();
void PlaceBuyNow();
void PlaceSellNow();
bool CalcRiskLots(const ENUM_ORDER_TYPE side, const double &prices[], const double sl, const string label, double &lots[]);
void CheckCutLoss();
int  GetInitialY(string name);
void CreateObject(string name, ENUM_OBJECT type, int win, int x, int y, int w, int h, color clr);
void CreateLabel(string name, int x, int y, string text, color clr);
void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr);
void CreateEdit(string name, int x, int y, int w, int h, string val);
void DelPO(ENUM_ORDER_TYPE type, ulong magic=0);
void CloseAllPositions(ulong magic);
void CloseAllOrders(ulong magic);
void ApplyQuoteVisibility();
void DrawNativeLabel(string name, string text, int x, int y, color clr);
void ActionHide();
void ActionHideQuote();
void ActionDrawLine();
void ActionScanSD();
void ActionBuyPending();
void ActionSellPending();
void ActionDelBuy();
void ActionDelSell();
void ActionClosePositions();
void ActionCloseOrders();
void ActionReset();
void ActionBuyNow();
void ActionSellNow();
void ApplyScanSDUI();
void ActionToggleCutProfit();
void ApplyCutProfitUI();
void ActionToggleTpMode();
void ApplyTpModeUI();
bool HotkeyModifiersFree();
void HandleHotkey(const long key);
double FindOppositeCutPrice(const bool isBuy, const double fromPrice, const double tpLimit);
double ClipTpToOppositeZone(const bool isBuy, const double entry, const double tp);
void ManageOppositeZoneCutProfit();
void ManageEmaCutProfit();
void RecalcTpIfDrawn();

#define CUT_DELAY_MS 2000 // jeda setelah [C] supaya sempat lewat mode tanpa aksi
ulong    g_cutModeChangedMs = 0;
bool     g_buyFloorTouched = false;
bool     g_sellCeilingTouched = false;
datetime g_initBarTime = 0;          // CutLoss menunggu candle baru setelah EA init

// Level yang dipertahankan saat ganti timeframe
string   g_savedNames[] = {"InpLayers", "InpRisk", "InpRatio",
                           "Buy_Floor", "Buy_Entry", "Buy_Stoploss", "Buy_CutLoss", "Buy_TP", "Buy_Area",
                           "Sell_Ceiling", "Sell_Entry", "Sell_Stoploss", "Sell_CutLoss", "Sell_TP", "Sell_Area"};
string   g_savedValues[];
double   g_savedFloor = 0.0;
double   g_savedCeiling = 0.0;

// Jarak garis proximal dari Floor / Ceiling, sebagai porsi range. Berubah saat garisnya digeser.
#define PROX_DEFAULT 0.24
double   g_buyProx  = PROX_DEFAULT;
double   g_sellProx = PROX_DEFAULT;
string   g_savedSymbol = "";

// Dibatasi di bawah garis tengah supaya TP tetap berada di sisi profit
double ClampProx(const double ratio) { return MathMax(0.01, MathMin(0.49, ratio)); }

void DrawProximalLine(const string name, const double price, const color clr)
{
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_HLINE, 0, 0, price);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTED, true);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DASH);
   }
   ObjectSetDouble(0, name, OBJPROP_PRICE, price);
}

// Garis proximal digeser user: simpan posisinya sebagai porsi range
void ApplyProximalDrag(const string name)
{
   if(ObjectFind(0, PREF+"Line_Floor") < 0 || ObjectFind(0, PREF+"Line_Ceiling") < 0) return;
   double pFloor   = ObjectGetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE);
   double pCeiling = ObjectGetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE);
   double range = MathAbs(pCeiling - pFloor);
   if(range <= 0.0) return;
   double price = ObjectGetDouble(0, name, OBJPROP_PRICE);
   if(name == PREF+"Line_BuyProx") g_buyProx  = ClampProx((price - pFloor) / range);
   else                            g_sellProx = ClampProx((pCeiling - price) / range);
}

// SL yang dikirim ke broker. Jika OFF, level SL hanya dipakai untuk menghitung lot
double BrokerSL(const double sl) { return InpUseStopLoss ? sl : 0.0; }

void SaveLevels()
{
   int n = ArraySize(g_savedNames);
   ArrayResize(g_savedValues, n);
   for(int i = 0; i < n; i++) g_savedValues[i] = ObjectGetString(0, PREF+g_savedNames[i], OBJPROP_TEXT);
   g_savedFloor   = (ObjectFind(0, PREF+"Line_Floor") >= 0)   ? ObjectGetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE)   : 0.0;
   g_savedCeiling = (ObjectFind(0, PREF+"Line_Ceiling") >= 0) ? ObjectGetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE) : 0.0;
   g_savedSymbol  = _Symbol;
}

void RestoreInputs()
{
   for(int i = 0; i < ArraySize(g_savedValues); i++)
      ObjectSetString(0, PREF+g_savedNames[i], OBJPROP_TEXT, g_savedValues[i]);
}

void RestoreLevels()
{
   RestoreInputs();
   if(g_savedFloor <= 0.0 || g_savedCeiling <= 0.0) return;
   CreateDrawingLines();
   ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, g_savedFloor);
   ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, g_savedCeiling);
   CalculateAndDrawAll();
   RestoreInputs(); // nilai yang diedit manual tidak boleh tertimpa hasil kalkulasi
}

//--- Plan: satu klik Buy/Sell Pending. Level plan dikunci saat order dibuat,
//--- jadi garis Floor/Ceiling bebas digeser untuk plan berikutnya.
//--- Komentar order "PC|<id>|<layer>/<jumlah>", level disimpan di Global Variable terminal.
#define PLAN_TAG "PC|"

struct PlanState
{
   long     id;
   bool     isBuy;
   bool     distalOpen; // layer terakhir (paling distal) sudah jadi posisi
   datetime firstTime;  // waktu posisi pertama dibuka
};

long g_lastPlanId = 0;

string PlanKey(const long id, const string field)
{
   return "PC_" + IntegerToString(InpMagicNumber) + "_" + IntegerToString(id) + "_" + field;
}

double PlanValue(const long id, const string field)
{
   string key = PlanKey(id, field);
   return GlobalVariableCheck(key) ? GlobalVariableGet(key) : 0.0;
}

// proximal 0 = aturan close di entry proximal tidak dipakai
long NewPlan(const double proximal, const double cutLoss)
{
   long id = (long)TimeCurrent();
   if(id <= g_lastPlanId) id = g_lastPlanId + 1;
   g_lastPlanId = id;
   GlobalVariableSet(PlanKey(id, "E"), proximal);
   GlobalVariableSet(PlanKey(id, "CL"), cutLoss);
   return id;
}

string PlanComment(const long id, const int layer, const int count)
{
   return PLAN_TAG + IntegerToString(id) + "|" + IntegerToString(layer) + "/" + IntegerToString(count);
}

bool ParsePlanComment(const string comment, long &id, int &layer, int &count)
{
   if(StringFind(comment, PLAN_TAG) != 0) return false;
   string parts[], nums[];
   if(StringSplit(comment, '|', parts) != 3) return false;
   if(StringSplit(parts[2], '/', nums) != 2) return false;
   id    = StringToInteger(parts[1]);
   layer = (int)StringToInteger(nums[0]);
   count = (int)StringToInteger(nums[1]);
   return (id > 0 && layer > 0 && count > 0);
}

// Tutup posisi plan. Layer terakhir ditutup paling akhir, supaya kalau ada yang gagal dicoba lagi
void ClosePlan(const long planId, const string reason)
{
   bool allClosed = true;
   for(int pass = 0; pass < 2; pass++)
   {
      if(pass == 1 && !allClosed) break;
      for(int i = PositionsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = PositionGetTicket(i);
         if(!PositionSelectByTicket(ticket)) continue;
         if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
         if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
         long id; int layer, count;
         if(!ParsePlanComment(PositionGetString(POSITION_COMMENT), id, layer, count) || id != planId) continue;
         if((layer == count) != (pass == 1)) continue;

         if(trade.PositionClose(ticket))
            Print(reason, " plan ", planId, " layer ", layer, " ticket ", ticket);
         else
         {
            allClosed = false;
            Print(reason, " gagal ticket ", ticket, ": ", trade.ResultRetcodeDescription());
         }
      }
   }

   // Sisa pending order plan ini ikut dihapus
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(!OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != InpMagicNumber) continue;
      long id; int layer, count;
      if(ParsePlanComment(OrderGetString(ORDER_COMMENT), id, layer, count) && id == planId)
         trade.OrderDelete(ticket);
   }
}

void ManagePlans()
{
   PlanState plans[];
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;
      long id; int layer, count;
      if(!ParsePlanComment(PositionGetString(POSITION_COMMENT), id, layer, count)) continue;

      int n = ArraySize(plans), k = 0;
      while(k < n && plans[k].id != id) k++;
      if(k == n)
      {
         ArrayResize(plans, n + 1);
         plans[k].id = id;
         plans[k].isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
         plans[k].distalOpen = false;
         plans[k].firstTime = (datetime)PositionGetInteger(POSITION_TIME);
      }
      if(count > 1 && layer == count) plans[k].distalOpen = true;
      plans[k].firstTime = (datetime)MathMin((long)plans[k].firstTime, PositionGetInteger(POSITION_TIME));
   }

   datetime curBar  = iTime(_Symbol, _Period, 0);
   double lastClose = iClose(_Symbol, _Period, 1);
   for(int k = 0; k < ArraySize(plans); k++)
   {
      bool isBuy = plans[k].isBuy;
      double proximal = PlanValue(plans[k].id, "E");
      double cutLoss  = PlanValue(plans[k].id, "CL");
      double mark = SymbolInfoDouble(_Symbol, isBuy ? SYMBOL_BID : SYMBOL_ASK);

      if(plans[k].distalOpen && proximal > 0 && mark > 0 && (isBuy ? mark >= proximal : mark <= proximal))
      {
         ClosePlan(plans[k].id, "Close di entry proximal");
         continue;
      }

      // Hanya candle yang close setelah posisi dibuka (dan setelah EA init / ganti timeframe)
      bool clReady = (curBar != g_initBarTime && curBar > plans[k].firstTime && lastClose > 0);
      if(InpUseCutLoss && clReady && cutLoss > 0 && (isBuy ? lastClose < cutLoss : lastClose > cutLoss))
         ClosePlan(plans[k].id, "CutLoss");
   }
}

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
//--- Batas risiko harian, jeda loss beruntun & countdown candle ---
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

string GVDayName()     { return "PIVOT_DAY_" + IntegerToString(InpMagicNumber); }
string GVStartEqName() { return "PIVOT_STARTEQ_" + IntegerToString(InpMagicNumber); }
string GVHaltName()    { return "PIVOT_HALT_" + IntegerToString(InpMagicNumber); }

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

bool WouldExceedDailyPositionLimit(const int extraPositions, string &reason)
{
   if(InpMaxTradesPerDay <= 0) return false;
   int trades = CountPositionsOpenedToday();
   if(trades + extraPositions <= InpMaxTradesPerDay) return false;
   reason = "Max trades per hari: " + IntegerToString(trades) + "/"
          + IntegerToString(InpMaxTradesPerDay) + " (mau tambah " + IntegerToString(extraPositions) + ")";
   return true;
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

void UpdateStatusLabel()
{
   double pct = GetDailyPnLPercent();
   int trades = CountPositionsOpenedToday();
   string posTxt = "  |  trades " + IntegerToString(trades) + "/" + IntegerToString(InpMaxTradesPerDay);
   string txt;
   color clr;
   if(IsHardStopActive())
   {
      txt = "HARD STOP " + DoubleToString(pct, 2) + "%  | OFF s/d 00:00" + posTxt;
      clr = clrOrangeRed;
   }
   else
   {
      txt = "Daily PnL " + DoubleToString(pct, 2) + "%  (incl. floating)" + posTxt;
      if(InpMaxTradesPerDay > 0 && trades >= InpMaxTradesPerDay) clr = clrOrangeRed;
      else if(InpHardDailyStop && pct <= -InpMaxDailyLossPercent * 0.7) clr = clrOrange;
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
   UpdateStatusLabel();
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
      return;
   }

   if(IsHardStopActive())
   {
      if(PositionsTotal() > 0 || OrdersTotal() > 0)
         FlattenAccount();
      return;
   }

   double pnlPct = GetDailyPnLPercent();
   if(pnlPct <= -InpMaxDailyLossPercent)
      TriggerHardDailyStop(pnlPct);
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
   // Teks OBJ_LABEL maksimal 63 karakter, jadi dipecah per baris
   DrawNativeLabel(PREF+"Block1", "TIDAK BISA OPEN POSISI", (PANEL_W + 20), 180, clrRed);
   DrawNativeLabel(PREF+"Block2", reason, (PANEL_W + 20), 200, clrRed);
   DrawNativeLabel(PREF+"Block3", BLOCK_WARNING, (PANEL_W + 20), 220, clrRed);
}

bool IsTradingBlocked(string &reason, const int extraPositions = 0)
{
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

   string txt = "WIB " + wibClock + "   Candle close in " + cd;
   color clr = (remain <= 10) ? clrOrangeRed : clrBlack;
   DrawNativeLabel(PREF + "Live_Clock", txt, (PANEL_W + 20), 50, clr);
}

//--- Penanda pivot ---
string   PIVOT_PREF;
datetime g_pivotBarTime = 0; // candle terakhir saat pivot digambar

void DrawPivotBullet(const bool isBuy, const datetime time, const double price)
{
   string name = PIVOT_PREF + (isBuy ? "B_" : "S_") + IntegerToString((long)time);
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, time, price)) return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, 159); // bullet Wingdings
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, isBuy ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_COLOR, isBuy ? InpPivotBuyColor : InpPivotSellColor);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, InpPivotSize);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, (isBuy ? "Pivot Buy @ " : "Pivot Sell @ ") + DoubleToString(price, _Digits));
}

// Pivot buy: low terendah dibanding N candle sebelumnya, lalu ada 2 candle bullish (tidak harus
// berurutan) di atas low tersebut sebelum low-nya ditembus. Pivot sell kebalikannya.
bool IsPivot(const MqlRates &rates[], const int i, const bool isBuy)
{
   double level = isBuy ? rates[i].low : rates[i].high;

   for(int k = 1; k <= InpPivotLeftBars; k++)
      if(isBuy ? rates[i+k].low <= level : rates[i+k].high >= level) return false;

   // Hanya candle yang sudah close (index 0 masih berjalan), supaya bullet tidak hilang-muncul
   int count = 0;
   for(int j = i - 1; j >= 1; j--)
   {
      if(isBuy ? rates[j].low < level : rates[j].high > level) return false;
      bool confirm = isBuy ? (rates[j].close > rates[j].open && rates[j].low > level)
                           : (rates[j].close < rates[j].open && rates[j].high < level);
      if(confirm && ++count == 2) return true;
   }
   return false;
}

// Digambar ulang hanya saat ada candle baru
void UpdatePivots()
{
   if(!InpShowPivot) return;
   datetime curBar = iTime(_Symbol, _Period, 0);
   if(curBar == 0 || curBar == g_pivotBarTime) return;

   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int left = MathMax(InpPivotLeftBars, 0);
   int total = CopyRates(_Symbol, _Period, 0, InpPivotScanBars + left + 1, rates);
   if(total <= left + 3) return; // history belum siap, dicoba lagi

   ObjectsDeleteAll(0, PIVOT_PREF);
   for(int i = total - 1 - left; i >= 3; i--)
   {
      if(IsPivot(rates, i, true))  DrawPivotBullet(true,  rates[i].time, rates[i].low);
      if(IsPivot(rates, i, false)) DrawPivotBullet(false, rates[i].time, rates[i].high);
   }
   g_pivotBarTime = curBar;
}

int OnInit() 
{ 
   // Membuat nama objek unik, contoh hasil: "PAC_12345_"
   PREF = "PIVOT_" + IntegerToString(InpMagicNumber) + "_";
   ZONE_PREF = "PIVOT_Z_" + IntegerToString(InpMagicNumber) + "_";
   PIVOT_PREF = "PIVOT_P_" + IntegerToString(InpMagicNumber) + "_";
   
   // Mengatur agar setiap kali EA ini mengirim order, Magic Number langsung terpasang otomatis
   trade.SetExpertMagicNumber(InpMagicNumber);
//    ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrLightGray);
   // Ganti timeframe tidak mereset pilihan tombol; selain itu ikut nilai input
   if(UninitializeReason() != REASON_CHARTCHANGE)
   {
      CutProfitMode = InpCutProfitMode;
      TpAtOppositeEntry = InpTpAtOppositeEntry;
   }
   CreateDashboard(); 

   // Ganti simbol juga REASON_CHARTCHANGE, level simbol lama tidak boleh dipakai
   if(UninitializeReason() == REASON_CHARTCHANGE && g_savedSymbol == _Symbol)
   {
      if(IsSDScanning) ScanSD();
      RestoreLevels();
   }
   else
   {
      g_buyFloorTouched = false;
      g_sellCeilingTouched = false;
      g_buyProx = g_sellProx = PROX_DEFAULT;
      if(g_savedSymbol != "" && g_savedSymbol != _Symbol) IsSDScanning = false;
   }
   ApplyScanSDUI();
   g_initBarTime = iTime(_Symbol, _Period, 0);
   g_pivotBarTime = 0;
   UpdatePivots();

   EmaHasPrev = false;
   EmaHandle = iMA(_Symbol, _Period, InpEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(EmaHandle == INVALID_HANDLE)
   {
      Print("Gagal membuat indikator EMA! Error Code: ", GetLastError());
      return(INIT_FAILED);
   }
   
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
   if(EmaHandle != INVALID_HANDLE)
   {
      IndicatorRelease(EmaHandle);
      EmaHandle = INVALID_HANDLE;
   }
   if(reason == REASON_CHARTCHANGE) SaveLevels();
   ObjectsDeleteAll(0, PREF); 
   ObjectsDeleteAll(0, ZONE_PREF); // Menghapus semua kotak dan tombol S&D sekaligus
   ObjectsDeleteAll(0, PIVOT_PREF);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, clrWhite);
}

void OnTick() { 
   CheckHardDailyStop();
   CheckLossCooldown();
   // CADANGAN: Jika OnTimer macet, jam akan tetap terupdate setiap kali ada tick harga baru
   UpdateLiveClock();
   ApplyQuoteVisibility();
   UpdatePivots();

   CheckCutLoss();
   ManagePlans();
   ManageOppositeZoneCutProfit();
   ManageEmaCutProfit();

   if(IsSDScanning)
   {
      static datetime lastBarTime = 0;
      datetime curBarTime = iTime(_Symbol, _Period, 0);
      if(curBarTime != lastBarTime)
      {
         lastBarTime = curBarTime;
         ScanSD();
         RecalcTpIfDrawn();
      }
   }
}

void OnTimer()
{
   UpdateLiveClock();
   CheckHardDailyStop();
   CheckLossCooldown();
   UpdateStatusLabel();
   UpdateBlockLabel();
   ApplyQuoteVisibility();
   UpdatePivots();
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Event Handling                                                    |
//+------------------------------------------------------------------+
void ActionHide()
{
   IsDashboardVisible = !IsDashboardVisible;
   ObjectSetString(0, PREF+"Hide", OBJPROP_TEXT, IsDashboardVisible ? "Hide [H]" : "Show [H]");
   for(int i=0; i<ObjectsTotal(0); i++) {
      string name = ObjectName(0, i);
      if(StringFind(name, PREF) != 0) continue;
      if(StringFind(name, PREF+"Line_") == 0 ||
         StringFind(name, PREF+"Calc_") == 0 ||
         StringFind(name, PREF+"Layer_") == 0) continue;
      if(name == PREF+"Hide" ||
         name == PREF+"HideQuote" ||
         name == PREF+"HdrPanel" ||
         name == PREF+"Title" ||
         name == PREF+"Live_Clock" ||
         name == PREF+"HardStop" ||
         StringFind(name, PREF+"Block") == 0 ||
         name == PREF+"Quote" ||
         name == PREF+"Quote2") continue;
      ObjectSetInteger(0, name, OBJPROP_YDISTANCE, IsDashboardVisible ? GetInitialY(name) : UI_OFFSCREEN);
   }
   ObjectSetInteger(0, PREF+"Hide", OBJPROP_YDISTANCE, HEADER_Y + 7);
   ObjectSetInteger(0, PREF+"HideQuote", OBJPROP_YDISTANCE, HEADER_Y + 7);
   ApplyQuoteVisibility();
}

void ActionHideQuote()
{
   IsQuoteVisible = !IsQuoteVisible;
   ObjectSetString(0, PREF+"HideQuote", OBJPROP_TEXT, IsQuoteVisible ? "Hide Q [U]" : "Show Q [U]");
   ApplyQuoteVisibility();
}

void ActionDrawLine()
{
   CreateDrawingLines();
   CalculateAndDrawAll();
}

void ApplyScanSDUI()
{
   if(ObjectFind(0, PREF+"BtnScanSD") < 0) return;
   if(IsSDScanning)
   {
      ObjectSetString(0, PREF+"BtnScanSD", OBJPROP_TEXT, "S&D: ON [A]");
      ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_BGCOLOR, clrGreen);
   }
   else
   {
      ObjectSetString(0, PREF+"BtnScanSD", OBJPROP_TEXT, "Scan S&D [A]");
      ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_BGCOLOR, clrDarkGreen);
   }
}

void ActionScanSD()
{
   IsSDScanning = !IsSDScanning;
   if(IsSDScanning) ScanSD();
   else ObjectsDeleteAll(0, ZONE_PREF);
   ApplyScanSDUI();
   RecalcTpIfDrawn();
}

void ApplyCutProfitUI()
{
   if(ObjectFind(0, PREF+"BtnCutProfit") < 0) return;
   string text = "Cut Profit: OFF [C]";
   color bg = clrDimGray;
   if(CutProfitMode == CUTPROFIT_SND)
   {
      text = "Cut Profit: S&D [C]";
      bg = clrGreen;
   }
   else if(CutProfitMode == CUTPROFIT_EMA)
   {
      text = "Cut Profit: EMA " + IntegerToString(InpEmaPeriod) + " [C]";
      bg = clrChocolate;
   }
   ObjectSetString(0, PREF+"BtnCutProfit", OBJPROP_TEXT, text);
   ObjectSetInteger(0, PREF+"BtnCutProfit", OBJPROP_BGCOLOR, bg);
}

// Urutan klik: OFF -> S&D -> EMA -> OFF
void ActionToggleCutProfit()
{
   if(CutProfitMode == CUTPROFIT_OFF)      CutProfitMode = CUTPROFIT_SND;
   else if(CutProfitMode == CUTPROFIT_SND) CutProfitMode = CUTPROFIT_EMA;
   else                                    CutProfitMode = CUTPROFIT_OFF;
   EmaHasPrev = false;
   g_cutModeChangedMs = GetTickCount64();
   ApplyCutProfitUI();
   RecalcTpIfDrawn();
}

void ApplyTpModeUI()
{
   if(ObjectFind(0, PREF+"BtnTpMode") < 0) return;
   ObjectSetString(0, PREF+"BtnTpMode", OBJPROP_TEXT, TpAtOppositeEntry ? "TP Pending: Entry Opposite [T]" : "TP Pending: Garis Tengah [T]");
   ObjectSetInteger(0, PREF+"BtnTpMode", OBJPROP_BGCOLOR, TpAtOppositeEntry ? clrDarkSlateBlue : clrTeal);
}

void ActionToggleTpMode()
{
   TpAtOppositeEntry = !TpAtOppositeEntry;
   ApplyTpModeUI();
   RecalcTpIfDrawn();
}

void ActionBuyPending()      { PlaceBuyPending(); }
void ActionSellPending()     { PlaceSellPending(); }
void ActionDelBuy()
{
   DelPO(ORDER_TYPE_BUY_LIMIT, InpMagicNumber);
   DelPO(ORDER_TYPE_BUY_STOP, InpMagicNumber);
}
void ActionDelSell()
{
   DelPO(ORDER_TYPE_SELL_LIMIT, InpMagicNumber);
   DelPO(ORDER_TYPE_SELL_STOP, InpMagicNumber);
}
void ActionClosePositions()  { CloseAllPositions(InpMagicNumber); }
void ActionCloseOrders()     { CloseAllOrders(InpMagicNumber); }
void ActionBuyNow()          { PlaceBuyNow(); }
void ActionSellNow()         { PlaceSellNow(); }

void ActionReset()
{
   ObjectsDeleteAll(0, PREF+"Line_");
   ObjectsDeleteAll(0, PREF+"Calc_");
   ObjectsDeleteAll(0, PREF+"Layer_");
   ObjectsDeleteAll(0, ZONE_PREF);
   g_buyProx = g_sellProx = PROX_DEFAULT;
   IsSDScanning = false;
   ApplyScanSDUI();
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

   if(key == 72) ActionHide();                 // H
   else if(key == 85) ActionHideQuote();       // U
   else if(key == 68) ActionDrawLine();        // D
   else if(key == 65) ActionScanSD();          // A
   else if(key == 66) ActionBuyPending();      // B
   else if(key == 83) ActionSellPending();     // S
   else if(key == 81) ActionDelBuy();          // Q
   else if(key == 87) ActionDelSell();         // W
   else if(key == 80) ActionClosePositions();  // P
   else if(key == 79) ActionCloseOrders();     // O
   else if(key == 82) ActionReset();           // R
   else if(key == 78) ActionBuyNow();          // N
   else if(key == 77) ActionSellNow();         // M
   else if(key == 67) ActionToggleCutProfit(); // C
   else if(key == 84) ActionToggleTpMode();    // T
   else return;

   ChartRedraw();
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id == CHARTEVENT_KEYDOWN)
   {
      HandleHotkey(lparam);
      return;
   }

   if(id == CHARTEVENT_OBJECT_DRAG) { 
      if(sparam == PREF+"Line_Floor" || sparam == PREF+"Line_Ceiling") CalculateAndDrawAll(); 
      else if(sparam == PREF+"Line_BuyProx" || sparam == PREF+"Line_SellProx") { ApplyProximalDrag(sparam); CalculateAndDrawAll(); }
      ChartRedraw(); 
   }
   
   if(id == CHARTEVENT_OBJECT_CLICK)
   {
      if(sparam == PREF+"Hide") { ActionHide(); ObjectSetInteger(0, PREF+"Hide", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"HideQuote") { ActionHideQuote(); ObjectSetInteger(0, PREF+"HideQuote", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BtnDraw") { ActionDrawLine(); ObjectSetInteger(0, PREF+"BtnDraw", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnScanSD") { ActionScanSD(); ObjectSetInteger(0, PREF+"BtnScanSD", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnCutProfit") { ActionToggleCutProfit(); ObjectSetInteger(0, PREF+"BtnCutProfit", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BtnTpMode") { ActionToggleTpMode(); ObjectSetInteger(0, PREF+"BtnTpMode", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BtnBuyL")  { ActionBuyPending(); ObjectSetInteger(0, PREF+"BtnBuyL", OBJPROP_STATE, false); }
      else if(sparam == PREF+"BtnSellL") { ActionSellPending(); ObjectSetInteger(0, PREF+"BtnSellL", OBJPROP_STATE, false); }
      else if(sparam == PREF+"DelBuy") { ActionDelBuy(); ObjectSetInteger(0, PREF+"DelBuy", OBJPROP_STATE, false); }
      else if(sparam == PREF+"DelSell") { ActionDelSell(); ObjectSetInteger(0, PREF+"DelSell", OBJPROP_STATE, false); }
      else if(sparam == PREF+"ClosePos") { ActionClosePositions(); ObjectSetInteger(0, PREF+"ClosePos", OBJPROP_STATE, false); }
      else if(sparam == PREF+"CloseOrd") { ActionCloseOrders(); ObjectSetInteger(0, PREF+"CloseOrd", OBJPROP_STATE, false); }
      else if(sparam == PREF+"Reset") { ActionReset(); ObjectSetInteger(0, PREF+"Reset", OBJPROP_STATE, false); ChartRedraw(); }
      else if(sparam == PREF+"BuyNow") { ActionBuyNow(); ObjectSetInteger(0, PREF+"BuyNow", OBJPROP_STATE, false); }
      else if(sparam == PREF+"SellNow") { ActionSellNow(); ObjectSetInteger(0, PREF+"SellNow", OBJPROP_STATE, false); }
      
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
            
            // Mengamankan penentuan Distal Line agar tidak terbalik antara Index 0 dan 1
            double distalLow  = MathMin(price1, price2);
            double distalHigh = MathMax(price1, price2);
            
            // Jika Demand (RBR/DBR), pindahkan garis Floor ke area bawah (distalLow)
            if(StringFind(sparam, "_RBR_") >= 0 || StringFind(sparam, "_DBR_") >= 0) {
               ObjectSetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE, distalLow);
            }
            // Jika Supply (DBD/RBD), pindahkan garis Ceiling ke area atas (distalHigh)
            else if(StringFind(sparam, "_DBD_") >= 0 || StringFind(sparam, "_RBD_") >= 0) {
               ObjectSetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE, distalHigh);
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
}

void UpdateDashboard()
{
   // 1. Ambil nilai harga dari input/dashboard Anda (Sesuaikan fungsinya jika berbeda)
   double bFloor   = GetInputValue("Buy_Floor");
   double bEntry   = GetInputValue("Buy_Entry");
   double sCeiling = GetInputValue("Sell_Ceiling");
   double sEntry   = GetInputValue("Sell_Entry");
   
   // Kalkulasi ukuran pips dinamis aman 4/5 digit broker
   double pipSize = (_Digits == 3 || _Digits == 5) ? _Point * 10 : _Point;
   if(pipSize == 0) pipSize = 0.1;

   double buyPips  = (bFloor > 0 && bEntry > 0) ? MathAbs(bFloor - bEntry) / pipSize : 0.0;
   double sellPips = (sCeiling > 0 && sEntry > 0) ? MathAbs(sCeiling - sEntry) / pipSize : 0.0;

   // --- [RENDER KODE DASHBOARD UTAMA ANDA SEBELUMNYA DI SINI] ---
   // Atur agar Z_ORDER tombol dashboard Anda bernilai tinggi (misal: 10) agar anti-terhalang kotak S&D
   // ObjectSetInteger(0, nama_tombol, OBJPROP_ZORDER, 10);
   

   // 2. RENDER BARIS BARU: AREA WIDTH PIPS (Di bawah TP)
   string buyPipsText  = "Area Width: " + DoubleToString(buyPips, 1) + " Pips";
   string sellPipsText = "Area Width: " + DoubleToString(sellPips, 1) + " Pips";
   
   int yArea   = IsDashboardVisible ? 140 : UI_OFFSCREEN;

   DrawNativeLabel(PREF + "Lbl_Buy_Area_Width", buyPipsText, 20, yArea, clrDarkSlateGray); 
   DrawNativeLabel(PREF + "Lbl_Sell_Area_Width", sellPipsText, 160, yArea, clrDarkSlateGray);
}

// --- SHOW / HIDE QUOTE LABELS ---
void ApplyQuoteVisibility()
{
   int yQuote  = IsQuoteVisible ? 75  : UI_OFFSCREEN;
   int yQuote2 = IsQuoteVisible ? 100 : UI_OFFSCREEN;

   DrawNativeLabel(PREF + "Quote",  "Re-Entry di Area yang sama Maksimal 3x Pantulan", (PANEL_W + 20), yQuote,  clrBlack);
   DrawNativeLabel(PREF + "Quote2", "Jam Trading: 05-08 WIB, 16-19 WIB",              (PANEL_W + 20), yQuote2, clrBlack);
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
// Harga zona disimpan di memori: membaca objek chart satu per satu sangat lambat
double g_supplyProximal[]; // base low zona DBD/RBD
double g_demandProximal[]; // base high zona RBR/DBR

void AddZonePrice(double &list[], const double price)
{
   int n = ArraySize(list);
   ArrayResize(list, n + 1, 32);
   list[n] = price;
}

void ScanSD() { 
   ObjectsDeleteAll(0, ZONE_PREF);
   ArrayResize(g_supplyProximal, 0);
   ArrayResize(g_demandProximal, 0);
   int limit = 2000; 
   int zonesFound = 0; 
   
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

            if(!shouldDraw) continue;

            // RBR/DBR: Close Leg Out di atas base | DBD/RBD: Close Leg Out di bawah base
            if((type == "RBR" || type == "DBR") && legOutClose <= baseHigh) continue;
            if((type == "DBD" || type == "RBD") && legOutClose >= baseLow) continue;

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

               if(legOutUp) AddZonePrice(g_demandProximal, baseHigh);
               else         AddZonePrice(g_supplyProximal, baseLow);

               zonesFound++;
            }
         }
      }
   }
   ChartRedraw();
   UpdateDashboard();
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
// Lot per layer agar total loss semua layer di SL = Risk % dari balance.
// side: ORDER_TYPE_BUY / ORDER_TYPE_SELL. Return 0 jika tidak bisa dihitung.
// Rasio per layer dari dashboard. Kurang dari jumlah layer: nilai terakhir diulang, lebih: diabaikan
bool GetLotRatios(const int count, double &ratios[])
{
   ArrayResize(ratios, count);
   string parts[];
   int n = StringSplit(ObjectGetString(0, PREF+"InpRatio", OBJPROP_TEXT), ',', parts);
   // Order tunggal (Buy/Sell Now) tidak memakai rasio
   if(count == 1) { ratios[0] = 1.0; return true; }
   if(n < 1) return false;
   for(int i = 0; i < count; i++)
   {
      ratios[i] = StringToDouble(parts[MathMin(i, n - 1)]);
      if(ratios[i] <= 0.0) return false;
   }
   return true;
}

// Lot per layer sebanding rasio, total rugi semua layer di SL maksimal Risk % dari balance
bool CalcRiskLots(const ENUM_ORDER_TYPE side, const double &prices[], const double sl, const string label, double &lots[])
{
   double riskPct = GetInputValue("InpRisk");
   double balance = AccountInfoDouble(ACCOUNT_BALANCE);
   if(riskPct <= 0 || balance <= 0 || sl <= 0)
   {
      Print(label, " batal: Risk %, balance, atau SL tidak valid.");
      return false;
   }

   int count = ArraySize(prices);
   double ratios[];
   if(!GetLotRatios(count, ratios))
   {
      Print(label, " batal: Lot Ratio tidak valid, contoh yang benar: 1,1,1,2,2");
      return false;
   }

   // Loss per 1.0 lot tiap layer jika kena SL, dan total loss berbobot rasio
   double lossPerLot[];
   ArrayResize(lossPerLot, count);
   double weightedLoss = 0.0;
   double minRatio = ratios[0];
   double maxRatio = ratios[0];
   for(int i = 0; i < count; i++)
   {
      double profit = 0.0;
      if(!OrderCalcProfit(side, _Symbol, 1.0, prices[i], sl, profit) || profit >= 0.0)
      {
         Print(label, " batal: risk tidak bisa dihitung, cek posisi SL ", DoubleToString(sl, _Digits),
               " terhadap harga ", DoubleToString(prices[i], _Digits));
         return false;
      }
      lossPerLot[i] = -profit;
      weightedLoss += lossPerLot[i] * ratios[i];
      minRatio = MathMin(minRatio, ratios[i]);
      maxRatio = MathMax(maxRatio, ratios[i]);
   }
   if(weightedLoss <= 0.0) return false;

   double minLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot  = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(lotStep <= 0.0) lotStep = 0.01;

   double riskMoney = balance * riskPct / 100.0;
   // Lot dasar (rasio 1), dibulatkan ke bawah supaya tidak melebihi risk
   double unit = MathFloor(riskMoney / weightedLoss / lotStep + 1e-8) * lotStep;
   // Lot dasar dijaga supaya perbandingan antar layer tidak rusak oleh batas lot broker
   if(maxLot > 0.0 && unit * maxRatio > maxLot) unit = MathFloor(maxLot / maxRatio / lotStep + 1e-8) * lotStep;
   if(unit * minRatio < minLot) unit = MathCeil(minLot / minRatio / lotStep - 1e-8) * lotStep;

   ArrayResize(lots, count);
   double actualRisk = 0.0;
   string lotList = "";
   for(int i = 0; i < count; i++)
   {
      double lot = MathFloor(unit * ratios[i] / lotStep + 1e-8) * lotStep;
      if(lot < minLot) lot = minLot;
      if(maxLot > 0.0 && lot > maxLot) lot = maxLot;
      lots[i] = NormalizeDouble(lot, 8);
      actualRisk += lots[i] * lossPerLot[i];
      lotList += (i > 0 ? " / " : "") + DoubleToString(lots[i], 2);
   }

   string currency = AccountInfoString(ACCOUNT_CURRENCY);
   Print(label, ": lot ", lotList, " (", count, " order), estimasi risk ",
         DoubleToString(actualRisk, 2), " ", currency, " (", DoubleToString(actualRisk / balance * 100.0, 2),
         "%), setting ", DoubleToString(riskPct, 2), "%");
   if(actualRisk > riskMoney + 0.005)
      Print(label, " PERINGATAN: lot minimal membuat risk melebihi setting.");

   return true;
}

// Buy Pending: layer di bawah Ask = Buy Limit, di atas Ask = Buy Stop
void PlaceBuyPending()
{
   // Pastikan objek trade menggunakan magic number chart ini sebelum mengirim pending order
   trade.SetExpertMagicNumber(InpMagicNumber);
   
   int layers = (int)GetInputValue("InpLayers");
   double entry = GetInputValue("Buy_Entry");
   double floor = GetInputValue("Buy_Floor");
   double sl = GetInputValue("Buy_Stoploss");
   double tp = GetInputValue("Buy_TP");
   if(layers < 1 || entry == 0 || floor == 0 || sl == 0 || tp == 0) return;
   double step = (layers > 1) ? (entry - floor) / (layers - 1) : 0;
   double prices[];
   ArrayResize(prices, layers);
   for(int i=0; i<layers; i++) prices[i] = NormalizeDouble(entry - (step * i), _Digits);

   string blockReason = "";
   if(IsTradingBlocked(blockReason, layers)) { NotifyBlocked("Buy Pending", blockReason); return; }

   double lots[];
   if(!CalcRiskLots(ORDER_TYPE_BUY, prices, sl, "Buy Pending", lots)) return;

   // Close di entry proximal hanya berlaku jika layer terakhir berupa limit order
   bool distalIsLimit = (prices[layers-1] < SymbolInfoDouble(_Symbol, SYMBOL_ASK));
   long planId = NewPlan(distalIsLimit ? prices[0] : 0.0, GetInputValue("Buy_CutLoss"));

   for(int i=0; i<layers; i++)
   {
      double price = prices[i];
      bool isLimit = (price < SymbolInfoDouble(_Symbol, SYMBOL_ASK));
      string kind = isLimit ? "Buy Limit" : "Buy Stop";
      string comment = PlanComment(planId, i+1, layers);
      bool sent = isLimit ? trade.BuyLimit(lots[i], price, _Symbol, BrokerSL(sl), tp, ORDER_TIME_GTC, 0, comment)
                          : trade.BuyStop(lots[i], price, _Symbol, BrokerSL(sl), tp, ORDER_TIME_GTC, 0, comment);
      if(!sent)
         Print(kind, " L", i+1, " @ ", DoubleToString(price, _Digits), " gagal: ", trade.ResultRetcodeDescription());
   }
}

// Sell Pending: layer di atas Bid = Sell Limit, di bawah Bid = Sell Stop
void PlaceSellPending()
{
   // Pastikan objek trade menggunakan magic number chart ini sebelum mengirim pending order
   trade.SetExpertMagicNumber(InpMagicNumber);
   
   int layers = (int)GetInputValue("InpLayers");
   double entry = GetInputValue("Sell_Entry");
   double ceiling = GetInputValue("Sell_Ceiling");
   double sl = GetInputValue("Sell_Stoploss");
   double tp = GetInputValue("Sell_TP");
   if(layers < 1 || entry == 0 || ceiling == 0 || sl == 0 || tp == 0) return;
   double step = (layers > 1) ? (ceiling - entry) / (layers - 1) : 0;
   double prices[];
   ArrayResize(prices, layers);
   for(int i=0; i<layers; i++) prices[i] = NormalizeDouble(entry + (step * i), _Digits);

   string blockReason = "";
   if(IsTradingBlocked(blockReason, layers)) { NotifyBlocked("Sell Pending", blockReason); return; }

   double lots[];
   if(!CalcRiskLots(ORDER_TYPE_SELL, prices, sl, "Sell Pending", lots)) return;

   // Close di entry proximal hanya berlaku jika layer terakhir berupa limit order
   bool distalIsLimit = (prices[layers-1] > SymbolInfoDouble(_Symbol, SYMBOL_BID));
   long planId = NewPlan(distalIsLimit ? prices[0] : 0.0, GetInputValue("Sell_CutLoss"));

   for(int i=0; i<layers; i++)
   {
      double price = prices[i];
      bool isLimit = (price > SymbolInfoDouble(_Symbol, SYMBOL_BID));
      string kind = isLimit ? "Sell Limit" : "Sell Stop";
      string comment = PlanComment(planId, i+1, layers);
      bool sent = isLimit ? trade.SellLimit(lots[i], price, _Symbol, BrokerSL(sl), tp, ORDER_TIME_GTC, 0, comment)
                          : trade.SellStop(lots[i], price, _Symbol, BrokerSL(sl), tp, ORDER_TIME_GTC, 0, comment);
      if(!sent)
         Print(kind, " L", i+1, " @ ", DoubleToString(price, _Digits), " gagal: ", trade.ResultRetcodeDescription());
   }
}

// Buy Now: SL = SL Buy Pending, TP = Entry Sell Pending
void PlaceBuyNow()
{
   trade.SetExpertMagicNumber(InpMagicNumber);

   double sl = NormalizeDouble(GetInputValue("Buy_Stoploss"), _Digits);
   double tp = NormalizeDouble(GetInputValue("Sell_Entry"), _Digits);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(sl <= 0 || tp <= 0)
   {
      Print("Buy Now batal: SL Buy atau Entry Sell masih kosong (Draw Line dulu).");
      return;
   }
   if(sl >= bid || tp <= ask)
   {
      Print("Buy Now batal: harga di luar range SL ", DoubleToString(sl, _Digits), " - TP ", DoubleToString(tp, _Digits));
      return;
   }
   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) { NotifyBlocked("Buy Now", blockReason); return; }
   double prices[1];
   prices[0] = ask;
   double lots[];
   if(!CalcRiskLots(ORDER_TYPE_BUY, prices, sl, "Buy Now", lots)) return;
   if(!trade.Buy(lots[0], _Symbol, ask, BrokerSL(sl), tp, "Buy Now"))
      Print("Buy Now gagal: ", trade.ResultRetcodeDescription());
}

// Sell Now: SL = SL Sell Pending, TP = Entry Buy Pending
void PlaceSellNow()
{
   trade.SetExpertMagicNumber(InpMagicNumber);

   double sl = NormalizeDouble(GetInputValue("Sell_Stoploss"), _Digits);
   double tp = NormalizeDouble(GetInputValue("Buy_Entry"), _Digits);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(sl <= 0 || tp <= 0)
   {
      Print("Sell Now batal: SL Sell atau Entry Buy masih kosong (Draw Line dulu).");
      return;
   }
   if(sl <= ask || tp >= bid)
   {
      Print("Sell Now batal: harga di luar range TP ", DoubleToString(tp, _Digits), " - SL ", DoubleToString(sl, _Digits));
      return;
   }
   string blockReason = "";
   if(IsTradingBlocked(blockReason, 1)) { NotifyBlocked("Sell Now", blockReason); return; }
   double prices[1];
   prices[0] = bid;
   double lots[];
   if(!CalcRiskLots(ORDER_TYPE_SELL, prices, sl, "Sell Now", lots)) return;
   if(!trade.Sell(lots[0], _Symbol, bid, BrokerSL(sl), tp, "Sell Now"))
      Print("Sell Now gagal: ", trade.ResultRetcodeDescription());
}

void CheckCutLoss()
{
   double bCL = GetInputValue("Buy_CutLoss");
   double sCL = GetInputValue("Sell_CutLoss");
   double bFloor = GetInputValue("Buy_Floor");
   double sCeiling = GetInputValue("Sell_Ceiling");
   double bEntry = GetInputValue("Buy_Entry");
   double sEntry = GetInputValue("Sell_Entry");
   double tp = GetInputValue("Buy_TP");
   
   // MENGGUNAKAN CLOSE CANDLE (Index 1 = Candle yang baru saja selesai/Close)
   double lastClose = iClose(_Symbol, _Period, 1);
   
   double closePrice = iClose(_Symbol, _Period, 0); // Menggunakan harga running saat ini
   
   // --- LOGIKA BUY ---
   // 1. Cut Loss Standar (Jika harga tembus ke bawah CutLoss Line) - Menyertakan InpMagicNumber
   // Candle [1] baru dipakai setelah ada candle yang close sejak EA init / ganti timeframe
   datetime curBar = iTime(_Symbol, _Period, 0);
   if(g_initBarTime == 0) g_initBarTime = curBar;
   bool clReady = (curBar != g_initBarTime && lastClose > 0);
   if(closePrice <= 0) return;

   if(InpUseCutLoss && clReady && bCL > 0 && lastClose < bCL) { 
      ClosePositionsByType(POSITION_TYPE_BUY, InpMagicNumber); 
   }
   // 2. Cut Profit/BEP (Jika harga sudah menyentuh Floor, lalu balik ke Entry awal)
   if(closePrice <= bFloor && bFloor > 0) g_buyFloorTouched = true; 
   
   double bTP = GetInputValue("Buy_TP");
   double sTP = GetInputValue("Sell_TP");
   if(bTP <= 0.0) bTP = tp;
   if(sTP <= 0.0) sTP = tp;

   if(g_buyFloorTouched && bFloor > 0 && bTP > 0 && closePrice >= bTP) {
      ClosePositionsByType(POSITION_TYPE_BUY, InpMagicNumber);
      g_buyFloorTouched = false; // Reset flag setelah close
   }

   // --- LOGIKA SELL ---
   // 1. Cut Loss Standar (Jika harga tembus ke atas CutLoss Line) - Menyertakan InpMagicNumber
   if(InpUseCutLoss && clReady && sCL > 0 && lastClose > sCL) { 
      ClosePositionsByType(POSITION_TYPE_SELL, InpMagicNumber); 
   }
   // 2. Cut Profit/BEP (Jika harga sudah menyentuh Ceiling, lalu balik ke Entry awal)
   if(closePrice >= sCeiling && sCeiling > 0) g_sellCeilingTouched = true;
   
   if(g_sellCeilingTouched && sCeiling > 0 && sTP > 0 && closePrice <= sTP) {
      ClosePositionsByType(POSITION_TYPE_SELL, InpMagicNumber);
      g_sellCeilingTouched = false; // Reset flag setelah close
   }
   
   // --- PERBAIKAN RESET FLAG MULTI-CHART ---
   // Menghitung total posisi hanya yang berasal dari Magic Number chart ini saja
   int activePositionsThisChart = 0;
   for(int i = PositionsTotal() - 1; i >= 0; i--) {
      ulong t = PositionGetTicket(i);
      if(PositionSelectByTicket(t)) {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagicNumber) {
            activePositionsThisChart++;
         }
      }
   }
   
   // Reset flag jika khusus chart dengan Magic Number ini tidak punya posisi lagi
   if(activePositionsThisChart == 0) {
      g_buyFloorTouched = false;
      g_sellCeilingTouched = false;
   }
}

// Helper function untuk merapikan kode closing (Sudah di-filter Magic Number)
void ClosePositionsByType(ENUM_POSITION_TYPE type, ulong magic) {
   for(int i=PositionsTotal()-1; i>=0; i--) {
      ulong t=PositionGetTicket(i);
      if(PositionSelectByTicket(t)) {
         // Validasi tiga lapis: Tipe Posisi cocok, Symbol cocok, DAN Magic Number cocok
         if(PositionGetInteger(POSITION_TYPE) == type && 
            PositionGetString(POSITION_SYMBOL) == _Symbol && 
            PositionGetInteger(POSITION_MAGIC) == magic &&
            StringFind(PositionGetString(POSITION_COMMENT), PLAN_TAG) != 0) {
            
            trade.PositionClose(t);
         }
      }
   }
}

void CalculateAndDrawAll()
{
   if(ObjectFind(0, PREF+"Line_Floor") < 0 || ObjectFind(0, PREF+"Line_Ceiling") < 0) return;
   double pFloor = ObjectGetDouble(0, PREF+"Line_Floor", OBJPROP_PRICE);
   double pCeiling = ObjectGetDouble(0, PREF+"Line_Ceiling", OBJPROP_PRICE);
   int layers = (int)GetInputValue("InpLayers");
   double range = MathAbs(pCeiling - pFloor);
   ObjectsDeleteAll(0, PREF+"Layer_"); ObjectsDeleteAll(0, PREF+"Calc_");
   double tpMid = pFloor + 0.5 * range;
   double bEntry = pFloor + g_buyProx * range; double bSL = pFloor - 0.25 * range; double bCL = pFloor - 0.08 * range; 
   double sEntry = pCeiling - g_sellProx * range; double sSL = pCeiling + 0.25 * range; double sCL = pCeiling + 0.08 * range;
   double bTarget = TpAtOppositeEntry ? sEntry : tpMid;
   double sTarget = TpAtOppositeEntry ? bEntry : tpMid;
   double bTP = ClipTpToOppositeZone(true,  bEntry, bTarget);
   double sTP = ClipTpToOppositeZone(false, sEntry, sTarget);
   
   double stepB = (layers > 1) ? (bEntry - pFloor) / (layers - 1) : 0;
   for(int i=1; i<layers; i++) UpdateLine(PREF+"Layer_Buy_"+IntegerToString(i), bEntry - (stepB * i), clrBlue);
   double stepS = (layers > 1) ? (pCeiling - sEntry) / (layers - 1) : 0;
   for(int i=1; i<layers; i++) UpdateLine(PREF+"Layer_Sell_"+IntegerToString(i), sEntry + (stepS * i), clrRed);
   DrawProximalLine(PREF+"Line_BuyProx", bEntry, clrBlue);
   DrawProximalLine(PREF+"Line_SellProx", sEntry, clrRed);
   
   UpdateLine(PREF+"Calc_B_TP", bTP, clrDarkGreen);
   UpdateLine(PREF+"Calc_S_TP", sTP, clrLimeGreen);
   UpdateLine(PREF+"Calc_B_SL", bSL, clrBlue); UpdateLine(PREF+"Calc_B_CL", bCL, clrDarkBlue);
   UpdateLine(PREF+"Calc_S_SL", sSL, clrRed); UpdateLine(PREF+"Calc_S_CL", sCL, clrDarkRed);
   
   UpdateInput("Buy_Floor", pFloor); UpdateInput("Buy_Entry", bEntry); UpdateInput("Buy_Stoploss", bSL); UpdateInput("Buy_CutLoss", bCL); UpdateInput("Buy_TP", bTP);
   UpdateInput("Sell_Ceiling", pCeiling); UpdateInput("Sell_Entry", sEntry); UpdateInput("Sell_Stoploss", sSL); UpdateInput("Sell_CutLoss", sCL); UpdateInput("Sell_TP", sTP);
   
   // Kalkulasi ukuran pips dinamis
   double pipSize = (_Digits == 3 || _Digits == 5) ? _Point * 10 : _Point;
   if(pipSize == 0) pipSize = 0.1;

   // 2. Hitung Nilai Pips
   double buyPips = 0.0;
   if(pFloor > 0 && bEntry > 0) buyPips = MathAbs(pFloor - bEntry) / pipSize;

   double sellPips = 0.0;
   if(pCeiling > 0 && sEntry > 0) sellPips = MathAbs(pCeiling - sEntry) / pipSize;
   
   UpdateInput("Buy_Area", buyPips);
   UpdateInput("Sell_Area", sellPips);
}

void CreateDashboard() {
   CreateObject("HdrPanel", OBJ_RECTANGLE_LABEL, 0, 10, HEADER_Y, PANEL_W, 40, clrBlack);
   ObjectSetInteger(0, PREF+"HdrPanel", OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(0, PREF+"HdrPanel", OBJPROP_BORDER_TYPE, BORDER_SUNKEN);
   
   CreateButton("Hide", 15, HEADER_Y + 7, 95, 25, "Hide [H]", clrGray, clrWhite);
   CreateButton("HideQuote", 115, HEADER_Y + 7, 120, 25, "Hide Q [U]", clrGray, clrWhite);
   ObjectSetInteger(0, PREF+"Hide", OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, PREF+"HideQuote", OBJPROP_FONTSIZE, 9);
   
   CreateLabel("Title", 250, HEADER_Y + 8, "Pivot and Control", clrWhite); 
   ObjectSetInteger(0, PREF+"Title", OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, PREF+"Title", OBJPROP_FONT, "Arial Bold");
   
   CreateObject("Panel", OBJ_RECTANGLE_LABEL, 0, 10, UI_Y, PANEL_W, PANEL_H, clrDarkSlateGray);
   ObjectSetInteger(0, PREF+"Panel", OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(0, PREF+"Panel", OBJPROP_BORDER_TYPE, BORDER_SUNKEN);
   
   int sellColumnX = 270;
   int editW = 120;
   
   CreateLabel("LblLayers", 20, UI_Y+12, "Layers:", clrOrange);
   CreateEdit("InpLayers", 130, UI_Y+18, editW, 25, "5");
   
   CreateLabel("LblRisk", sellColumnX, UI_Y+12, "Risk %:", clrOrange);
   CreateEdit("InpRisk", sellColumnX + 110, UI_Y+18, editW, 25, DoubleToString(InpRiskPercent, 2));
   
   CreateLabel("LblRatio", 20, UI_Y+45, "Lot Ratio:", clrOrange);
   CreateEdit("InpRatio", 130, UI_Y+48, sellColumnX + 110 + editW - 130, 25, InpLotRatio); // sampai tepi kanan kolom Sell
   
   CreateButton("BtnDraw", 20, UI_Y+80, 230, 30, "Draw Line [D]", clrPurple, clrWhite);
   CreateButton("BtnScanSD", sellColumnX, UI_Y+80, 230, 30, "Scan S&D [A]", clrDarkGreen, clrWhite);
   
   CreateLabel("HdrBuy", 20, UI_Y + 130, "--- Buy Pending ---", clrOrange);
   CreateLabel("HdrSell", sellColumnX, UI_Y + 130, "--- Sell Pending ---", clrOrange);
   
   string bLabels[]={"Floor","Entry","Stoploss","CutLoss","TP","Area"};
   string sLabels[]={"Ceiling","Entry","Stoploss","CutLoss","TP","Area"};
   
   for(int i=0; i<6; i++) {
      int rowY = UI_Y + 165 + (i * 30);
      int editY = rowY + 4;
      
      CreateLabel("LB_"+bLabels[i], 20, rowY, bLabels[i], clrOrange);
      CreateEdit("Buy_"+bLabels[i], 130, editY, editW, 25, "0.00");
      
      CreateLabel("LS_"+sLabels[i], sellColumnX, rowY, sLabels[i], clrOrange);
      CreateEdit("Sell_"+sLabels[i], sellColumnX + 110, editY, editW, 25, "0.00");
   }
   
   CreateButton("BtnBuyL", 20, UI_Y + 370, 230, 30, "Buy Pending [B]", clrBlue, clrWhite);
   CreateButton("BtnSellL", sellColumnX, UI_Y + 370, 230, 30, "Sell Pending [S]", clrOrange, clrWhite);
   
   CreateButton("DelBuy", 20, UI_Y + 410, 230, 30, "Del Buy [Q]", clrBlue, clrWhite);
   CreateButton("DelSell", sellColumnX, UI_Y + 410, 230, 30, "Del Sell [W]", clrBrown, clrWhite);
   
   CreateButton("ClosePos", 20, UI_Y + 450, PANEL_W-20, 30, "Close Positions [P]", clrDarkRed, clrWhite);
   CreateButton("CloseOrd", 20, UI_Y + 490, PANEL_W-20, 30, "Close All Orders [O]", clrMaroon, clrWhite);
   CreateButton("Reset", 20, UI_Y + 530, PANEL_W-20, 30, "Reset Lines & Calc [R]", clrGray, clrBlack);
   CreateButton("BuyNow", 20, UI_Y + 570, 230, 30, "Buy Now [N]", clrDodgerBlue, clrWhite);
   CreateButton("SellNow", sellColumnX, UI_Y + 570, 230, 30, "Sell Now [M]", clrOrangeRed, clrWhite);
   CreateButton("BtnCutProfit", 20, UI_Y + 610, PANEL_W-20, 30, "Cut Profit", clrDimGray, clrWhite);
   ApplyCutProfitUI();
   CreateButton("BtnTpMode", 20, UI_Y + 650, PANEL_W-20, 30, "TP Pending", clrTeal, clrWhite);
   ApplyTpModeUI();
   ApplyQuoteVisibility();

   // Tambahkan ini di setiap fungsi pembuatan tombol/label dashboard Anda
   ObjectSetInteger(0, "BtnBuyL", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "BtnSellL", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "DelBuy", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "DelSell", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "ClosePos", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "CloseOrd", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "Reset", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "BuyNow", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
   ObjectSetInteger(0, "SellNow", OBJPROP_ZORDER, 10); // Angka 10 memastikan dashboard berada di paling depan
}

void CreateDrawingLines() { 
   double p=SymbolInfoDouble(_Symbol, SYMBOL_BID); 
   ObjectCreate(0, PREF+"Line_Floor", OBJ_HLINE, 0, 0, p-200*_Point); 
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_SELECTABLE, true); 
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_SELECTED, true);
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_COLOR, clrBlue);
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, PREF+"Line_Floor", OBJPROP_WIDTH, 2);
   
   ObjectCreate(0, PREF+"Line_Ceiling", OBJ_HLINE, 0, 0, p+200*_Point); 
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_SELECTABLE, true); 
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_SELECTED, true);
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_COLOR, clrRed);
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_STYLE, STYLE_SOLID);
   ObjectSetInteger(0, PREF+"Line_Ceiling", OBJPROP_WIDTH, 2);
   ChartRedraw();
}

double GetInputValue(string name) { return StringToDouble(ObjectGetString(0, PREF+name, OBJPROP_TEXT)); }
void UpdateLine(string name, double price, color clr) { if(ObjectFind(0, name) < 0) ObjectCreate(0, name, OBJ_HLINE, 0, 0, price); ObjectSetDouble(0, name, OBJPROP_PRICE, price); ObjectSetInteger(0, name, OBJPROP_COLOR, clr); ObjectSetInteger(0, name, OBJPROP_STYLE, STYLE_DOT); }
void UpdateInput(string name, double price) { ObjectSetString(0, PREF+name, OBJPROP_TEXT, DoubleToString(price, _Digits)); }
void CreateObject(string name, ENUM_OBJECT type, int win, int x, int y, int w, int h, color clr) { ObjectCreate(0, PREF+name, type, win, 0, 0); ObjectSetInteger(0, PREF+name, OBJPROP_XDISTANCE, x); ObjectSetInteger(0, PREF+name, OBJPROP_YDISTANCE, y); ObjectSetInteger(0, PREF+name, OBJPROP_XSIZE, w); ObjectSetInteger(0, PREF+name, OBJPROP_YSIZE, h); }
void CreateLabel(string name, int x, int y, string text, color clr) { CreateObject(name, OBJ_LABEL, 0, x, y, 0, 0, clr); ObjectSetString(0, PREF+name, OBJPROP_TEXT, text); ObjectSetString(0, PREF+name, OBJPROP_FONT, "Arial"); }
void CreateButton(string name, int x, int y, int w, int h, string text, color bg, color txtClr) { CreateObject(name, OBJ_BUTTON, 0, x, y, w, h, bg); ObjectSetString(0, PREF+name, OBJPROP_TEXT, text); ObjectSetInteger(0, PREF+name, OBJPROP_BGCOLOR, bg); ObjectSetInteger(0, PREF+name, OBJPROP_COLOR, txtClr); ObjectSetString(0, PREF+name, OBJPROP_FONT, "Arial Bold"); }
void CreateEdit(string name, int x, int y, int w, int h, string val) { 
   CreateObject(name, OBJ_EDIT, 0, x, y, w, h, clrWhite); 
   ObjectSetString(0, PREF+name, OBJPROP_TEXT, val); 
   ObjectSetInteger(0, PREF+name, OBJPROP_BGCOLOR, clrWhite); 
   ObjectSetInteger(0, PREF+name, OBJPROP_COLOR, clrBlack);   
   ObjectSetString(0, PREF+name, OBJPROP_FONT, "Consolas"); 
}
// KODE BARU: Menambahkan parameter ulong magic dengan nilai default
void DelPO(ENUM_ORDER_TYPE type, ulong magic = 0)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(ticket > 0)
      {
         if(OrderGetString(ORDER_SYMBOL) == _Symbol)
         {
            // Saring berdasarkan tipe order dan Magic Number chart aktif
            if(OrderGetInteger(ORDER_TYPE) == type && OrderGetInteger(ORDER_MAGIC) == magic)
            {
               // trade adalah nama objek CTrade bawaan EA Anda
               trade.OrderDelete(ticket); 
            }
         }
      }
   }
}
void CloseAllPositions(ulong magic)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != magic) continue;
      trade.PositionClose(ticket);
   }
}

void CloseAllOrders(ulong magic)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong ticket = OrderGetTicket(i);
      if(!OrderSelect(ticket)) continue;
      if(OrderGetString(ORDER_SYMBOL) != _Symbol) continue;
      if((ulong)OrderGetInteger(ORDER_MAGIC) != magic) continue;
      trade.OrderDelete(ticket);
   }
}

void RecalcTpIfDrawn()
{
   if(ObjectFind(0, PREF+"Line_Floor") >= 0 && ObjectFind(0, PREF+"Line_Ceiling") >= 0)
      CalculateAndDrawAll();
}

// Buy: supply proximal (base low). Sell: demand proximal (base high).
double FindOppositeCutPrice(const bool isBuy, const double fromPrice, const double tpLimit)
{
   double cut = 0.0;
   if(isBuy)
   {
      for(int i = ArraySize(g_supplyProximal) - 1; i >= 0; i--)
      {
         double proximal = g_supplyProximal[i];
         if(proximal > fromPrice && proximal < tpLimit && (cut == 0.0 || proximal < cut)) cut = proximal;
      }
   }
   else
   {
      for(int i = ArraySize(g_demandProximal) - 1; i >= 0; i--)
      {
         double proximal = g_demandProximal[i];
         if(proximal < fromPrice && proximal > tpLimit && (cut == 0.0 || proximal > cut)) cut = proximal;
      }
   }
   return cut;
}

double ClipTpToOppositeZone(const bool isBuy, const double entry, const double tp)
{
   if(CutProfitMode != CUTPROFIT_SND || !IsSDScanning) return tp;
   double cut = FindOppositeCutPrice(isBuy, entry, tp);
   if(cut <= 0.0) return tp;

   double stops = (double)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;
   if(stops <= 0.0) stops = _Point;
   if(MathAbs(cut - entry) < stops) return tp;

   return NormalizeDouble(cut, _Digits);
}

void ManageOppositeZoneCutProfit()
{
   if(CutProfitMode != CUTPROFIT_SND) return;
   if(!IsSDScanning) return;
   if(GetTickCount64() - g_cutModeChangedMs < CUT_DELAY_MS) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      bool isBuy = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY);
      double sl    = PositionGetDouble(POSITION_SL);
      double tp    = PositionGetDouble(POSITION_TP);
      double bid   = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double ask   = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double mark  = isBuy ? bid : ask;
      double tpLimit = tp;

      if(tpLimit <= 0.0)
         tpLimit = isBuy ? GetInputValue("Buy_TP") : GetInputValue("Sell_TP");
      if(tpLimit <= 0.0)
         tpLimit = isBuy ? (mark + 100000 * _Point) : (mark - 100000 * _Point);

      double cut = FindOppositeCutPrice(isBuy, mark, tpLimit);
      if(cut <= 0.0) continue;

      if((isBuy && bid >= cut) || (!isBuy && ask <= cut))
      {
         if(trade.PositionClose(ticket))
            Print("Cut profit di S&D lawan @ ", DoubleToString(cut, _Digits), " ticket ", ticket);
         continue;
      }

      if(tp <= 0.0 || (isBuy && cut < tp - _Point) || (!isBuy && cut > tp + _Point))
      {
         if(trade.PositionModify(ticket, sl, NormalizeDouble(cut, _Digits)))
            Print("TP dipotong ke S&D lawan @ ", DoubleToString(cut, _Digits), " ticket ", ticket);
      }
   }
}

// Tutup semua posisi (profit maupun rugi) saat harga (Bid) menyentuh / memotong EMA candle berjalan
void ManageEmaCutProfit()
{
   if(CutProfitMode != CUTPROFIT_EMA) return;
   if(GetTickCount64() - g_cutModeChangedMs < CUT_DELAY_MS) return;

   double ema[1];
   if(CopyBuffer(EmaHandle, 0, 0, 1, ema) != 1) return;

   double bid  = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double diff = bid - ema[0];
   bool touched = EmaHasPrev && ((EmaPrevDiff < 0.0 && diff >= 0.0) || (EmaPrevDiff > 0.0 && diff <= 0.0));

   // Jika tepat di garis EMA, simpan sisi sebelumnya supaya tidak terhitung dua kali
   if(diff != 0.0)
   {
      EmaPrevDiff = diff;
      EmaHasPrev = true;
   }
   if(!touched) return;

   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(!PositionSelectByTicket(ticket)) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if((ulong)PositionGetInteger(POSITION_MAGIC) != InpMagicNumber) continue;

      if(trade.PositionClose(ticket))
         Print("Close sentuh EMA ", InpEmaPeriod, " @ ", DoubleToString(ema[0], _Digits), " ticket ", ticket);
      else
         Print("Close sentuh EMA gagal ticket ", ticket, ": ", trade.ResultRetcodeDescription());
   }
}

int GetInitialY(string name) {
   if(name == PREF+"HdrPanel") return HEADER_Y;
   if(name == PREF+"Hide" || name == PREF+"HideQuote") return HEADER_Y + 7;
   if(name == PREF+"Title") return HEADER_Y + 2;
   if(name == PREF+"Live_Clock") return 50;
   if(name == PREF+"Quote") return 75;
   if(name == PREF+"Quote2") return 100;
   if(name == PREF+"Panel") return UI_Y;
   if(name == PREF+"LblLayers" || name == PREF+"LblRisk") return UI_Y + 12;
   if(name == PREF+"InpLayers" || name == PREF+"InpRisk") return UI_Y + 18;
   if(name == PREF+"LblRatio") return UI_Y + 45;
   if(name == PREF+"InpRatio") return UI_Y + 48;
   if(name == PREF+"BtnDraw" || name == PREF+"BtnScanSD") return UI_Y + 80;
   if(name == PREF+"HdrBuy" || name == PREF+"HdrSell") return UI_Y + 130;
   if(name == PREF+"Lbl_Buy_Area_Width" || name == PREF+"Lbl_Sell_Area_Width") return 140;

   string bLabels[]={"Floor","Entry","Stoploss","CutLoss","TP","Area"};
   string sLabels[]={"Ceiling","Entry","Stoploss","CutLoss","TP","Area"};
   for(int i=0; i<6; i++) {
      int rowY = UI_Y + 165 + (i * 30);
      if(name == PREF+"LB_"+bLabels[i] || name == PREF+"LS_"+sLabels[i]) return rowY;
      if(name == PREF+"Buy_"+bLabels[i] || name == PREF+"Sell_"+sLabels[i]) return rowY + 4;
   }

   if(name == PREF+"BtnBuyL" || name == PREF+"BtnSellL") return UI_Y + 370;
   if(name == PREF+"DelBuy" || name == PREF+"DelSell") return UI_Y + 410;
   if(name == PREF+"ClosePos") return UI_Y + 450;
   if(name == PREF+"CloseOrd") return UI_Y + 490;
   if(name == PREF+"Reset") return UI_Y + 530;
   if(name == PREF+"BuyNow" || name == PREF+"SellNow") return UI_Y + 570;
   if(name == PREF+"BtnCutProfit") return UI_Y + 610;
   if(name == PREF+"BtnTpMode") return UI_Y + 650;
   return UI_Y;
}