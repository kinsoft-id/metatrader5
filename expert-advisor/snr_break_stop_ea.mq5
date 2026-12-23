//+------------------------------------------------------------------+
//|                                           snr_break_stop_ea.mq5  |
//| Breakout dengan level S/R pivot (logika support_and_resistance_  |
//| with_break, LuxAlgo): Buy Stop di resistance, Sell Stop di       |
//| support, TP di level S/R terdekat berikutnya.                    |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "Pending Buy Stop/Sell Stop di pivot S/R, TP di S/R terdekat."
#property strict
#include <Trade\Trade.mqh>

input int    InpLeftBars      = 15;     // Left Bars (pivot)
input int    InpRightBars     = 15;     // Right Bars (pivot)
input int    InpScanBars      = 600;    // Jarak mundur mencari level S/R
input double InpBufferATR     = 0.05;   // Buffer entry di luar level (x ATR)
input int    InpAtrPeriod     = 14;     // Periode ATR (TF chart)
input int    InpSlMode        = 0;      // 0 = SL di level seberang, 1 = SL = ATR x mult, 2 = SL = frac x jarak entry ke TP
input double InpSlTpFrac      = 0.5;    // Mode 2: jarak SL = frac x jarak entry ke TP
input double InpSlAtrMult     = 1.5;    // Mode 1: SL (x ATR)
input double InpSlBufferATR   = 0.10;   // Mode 0: buffer SL di luar level seberang (x ATR)
input bool   InpTpUseBoth     = true;   // TP boleh di pivot high maupun pivot low terdekat
input double InpMinTpATR      = 0.5;    // Jarak TP minimal dari entry (x ATR)
input double InpMinRR         = 0.8;    // RR minimal (TP/SL), di bawah ini order tidak dipasang
input double InpMaxRangeATR   = 12.0;   // Jarak R-S maks (x ATR), 0 = OFF
input double InpMinRangeATR   = 1.0;    // Jarak R-S min (x ATR), 0 = OFF
input bool   InpOncePerLevel  = true;   // Satu level hanya ditrade sekali
input int    InpEmaPeriod     = 0;      // Filter tren: periode EMA (0 = OFF). Buy hanya di atas EMA, sell hanya di bawah
input ENUM_TIMEFRAMES InpEmaTF = PERIOD_H1; // TF EMA filter tren
input bool   InpTradeBuy      = true;
input bool   InpTradeSell     = true;
input int    InpHourFrom      = 0;      // Jam server pasang order mulai
input int    InpHourTo        = 24;     // Jam server pasang order selesai (eksklusif)
input double InpRiskPercent   = 1.0;    // Risk % balance per trade
input ulong  InpMagic         = 770031;

CTrade   trade;
int      hAtr = INVALID_HANDLE, hEma = INVALID_HANDLE;
datetime lastBar = 0;
double   lastBuyLevel = 0, lastSellLevel = 0;   // level terakhir yang sudah ditrade (terisi)
double   pendBuyLevel = 0, pendSellLevel = 0;   // level order pending saat ini

int OnInit()
{
   hAtr = iATR(_Symbol, _Period, InpAtrPeriod);
   if(hAtr == INVALID_HANDLE) return INIT_FAILED;
   if(InpEmaPeriod > 0)
   {
      hEma = iMA(_Symbol, InpEmaTF, InpEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
      if(hEma == INVALID_HANDLE) return INIT_FAILED;
   }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFilling(ORDER_FILLING_RETURN);
   return INIT_SUCCEEDED;
}
void OnDeinit(const int reason) { if(hAtr != INVALID_HANDLE) IndicatorRelease(hAtr); if(hEma != INVALID_HANDLE) IndicatorRelease(hEma); }

bool HasPosition()
{
   for(int k = PositionsTotal() - 1; k >= 0; k--)
   {
      ulong t = PositionGetTicket(k);
      if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic) return true;
   }
   return false;
}

int CountPendings()
{
   int n = 0;
   for(int k = OrdersTotal() - 1; k >= 0; k--)
   {
      ulong t = OrderGetTicket(k);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic) n++;
   }
   return n;
}

void DeletePendings()
{
   for(int k = OrdersTotal() - 1; k >= 0; k--)
   {
      ulong t = OrderGetTicket(k);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic) trade.OrderDelete(t);
   }
}

double CalcLot(double entry, double sl, bool isBuy)
{
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0, loss = 0;
   if(!OrderCalcProfit(isBuy ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, entry, sl, loss) || loss == 0) return 0;
   double lot = risk / MathAbs(loss);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   lot = MathFloor(lot / step) * step;
   return MathMax(mn, MathMin(mx, lot));
}

//+------------------------------------------------------------------+
//| Kumpulkan semua pivot. Index 0 = bar berjalan. Pivot di center c |
//| baru dianggap terkonfirmasi untuk bar 0 jika c >= right + 1      |
//| (setara fixnan(pivothigh(l,r)[1]) pada indikator).               |
//+------------------------------------------------------------------+
bool IsPivotHigh(const double &h[], int c, int n)
{
   double v = h[c];
   for(int k = 1; k <= InpLeftBars;  k++) if(h[c + k] >= v) return false;
   for(int k = 1; k <= InpRightBars; k++) if(h[c - k] >= v) return false;
   return true;
}
bool IsPivotLow(const double &l[], int c, int n)
{
   double v = l[c];
   for(int k = 1; k <= InpLeftBars;  k++) if(l[c + k] <= v) return false;
   for(int k = 1; k <= InpRightBars; k++) if(l[c - k] <= v) return false;
   return true;
}

void OnTick()
{
   if(HasPosition())
   {
      for(int k = PositionsTotal() - 1; k >= 0; k--)
      {
         ulong t = PositionGetTicket(k);
         if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic)
         {
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) lastBuyLevel = pendBuyLevel;
            else lastSellLevel = pendSellLevel;
         }
      }
      if(CountPendings() > 0) DeletePendings();
      return;
   }

   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == lastBar) return;
   lastBar = bar;
   DeletePendings();

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(dt.hour < InpHourFrom || dt.hour >= InpHourTo) return;

   double atrb[1];
   if(CopyBuffer(hAtr, 0, 1, 1, atrb) != 1 || atrb[0] <= 0) return;
   double atr = atrb[0];

   int n = InpScanBars + InpLeftBars + InpRightBars + 2;
   double hi[], lo[];
   ArraySetAsSeries(hi, true); ArraySetAsSeries(lo, true);
   if(CopyHigh(_Symbol, _Period, 0, n, hi) != n || CopyLow(_Symbol, _Period, 0, n, lo) != n) return;

   //--- cari level terbaru (R, S) dan simpan semua pivot
   double R = 0, S = 0;
   double pH[], pL[]; int nH = 0, nL = 0;
   ArrayResize(pH, 0, 64); ArrayResize(pL, 0, 64);
   for(int c = InpRightBars + 1; c < n - InpLeftBars; c++)
   {
      if(IsPivotHigh(hi, c, n))
      {
         if(R == 0) R = hi[c];
         ArrayResize(pH, nH + 1); pH[nH++] = hi[c];
      }
      if(IsPivotLow(lo, c, n))
      {
         if(S == 0) S = lo[c];
         ArrayResize(pL, nL + 1); pL[nL++] = lo[c];
      }
   }
   if(R == 0 || S == 0 || R <= S) return;
   double w = R - S;
   if(InpMaxRangeATR > 0 && w > InpMaxRangeATR * atr) return;
   if(InpMinRangeATR > 0 && w < InpMinRangeATR * atr) return;

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   bool allowBuy = InpTradeBuy, allowSell = InpTradeSell;
   if(hEma != INVALID_HANDLE)
   {
      double e[1];
      if(CopyBuffer(hEma, 0, 1, 1, e) != 1) return;
      double c = iClose(_Symbol, InpEmaTF, 1);
      allowBuy = allowBuy && c > e[0];
      allowSell = allowSell && c < e[0];
   }
   if(ask >= R || bid <= S) return;   // harga harus di dalam S..R
   double buf = InpBufferATR * atr;
   double minTp = InpMinTpATR * atr;
   int dig = _Digits;

   //--- BUY STOP di resistance
   if(allowBuy && !(InpOncePerLevel && lastBuyLevel == R))
   {
      double entry = NormalizeDouble(R + buf, dig), tp = 0;
      double best = DBL_MAX;
      for(int i = 0; i < nH; i++) if(pH[i] > entry + minTp && pH[i] < best) best = pH[i];
      if(InpTpUseBoth) for(int i = 0; i < nL; i++) if(pL[i] > entry + minTp && pL[i] < best) best = pL[i];
      if(best < DBL_MAX) tp = NormalizeDouble(best, dig);
      double sl = (InpSlMode == 0) ? S - InpSlBufferATR * atr : (InpSlMode == 2 ? entry - InpSlTpFrac * (tp - entry) : entry - InpSlAtrMult * atr);
      sl = NormalizeDouble(sl, dig);
      if(tp > 0 && entry > ask && sl < entry && (tp - entry) / (entry - sl) >= InpMinRR)
      {
         double lot = CalcLot(entry, sl, true);
         if(lot > 0 && trade.BuyStop(lot, entry, _Symbol, sl, tp)) pendBuyLevel = R;
      }
   }
   //--- SELL STOP di support
   if(allowSell && !(InpOncePerLevel && lastSellLevel == S))
   {
      double entry = NormalizeDouble(S - buf, dig), tp = 0;
      double best = 0;
      for(int i = 0; i < nL; i++) if(pL[i] < entry - minTp && pL[i] > best) best = pL[i];
      if(InpTpUseBoth) for(int i = 0; i < nH; i++) if(pH[i] < entry - minTp && pH[i] > best) best = pH[i];
      if(best > 0) tp = NormalizeDouble(best, dig);
      double sl = (InpSlMode == 0) ? R + InpSlBufferATR * atr : (InpSlMode == 2 ? entry + InpSlTpFrac * (entry - tp) : entry + InpSlAtrMult * atr);
      sl = NormalizeDouble(sl, dig);
      if(tp > 0 && entry < bid && sl > entry && (entry - tp) / (sl - entry) >= InpMinRR)
      {
         double lot = CalcLot(entry, sl, false);
         if(lot > 0 && trade.SellStop(lot, entry, _Symbol, sl, tp)) pendSellLevel = S;
      }
   }
}
//+------------------------------------------------------------------+
