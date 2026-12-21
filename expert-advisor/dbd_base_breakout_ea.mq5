//+------------------------------------------------------------------+
//|                                         dbd_base_breakout_ea.mq5 |
//| Drop-Base-Drop (sell) / Rally-Base-Rally (buy) breakout backtest |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "Leg-in impulsif, 1..N candle base (body kecil), leg-out impulsif menembus base."
#property strict
#include <Trade\Trade.mqh>

input double InpBaseBodyPct    = 30.0;  // Body maks candle base (% range), sama dgn basecandle.mq5
input double InpImpulsiveRatio = 0.55;  // Body min leg-in/leg-out (rasio terhadap range)
input int    InpMaxBase        = 4;     // Maks candle base berurutan
input bool   InpTradeSell      = true;  // Trade DBD (sell)
input bool   InpTradeBuy       = true;  // Trade RBR (buy)
input bool   InpUseEmaFilter   = true;  // Sell hanya di bawah EMA, buy hanya di atas EMA
input int    InpEmaPeriod      = 50;    // Periode EMA
input double InpRR             = 2.0;   // TP = RR x jarak SL
input double InpBufferPoints   = 20;    // Buffer entry/SL (points)
input int    InpExpiryBars     = 8;     // Pending dibatalkan setelah N bar
input double InpRiskPercent    = 1.0;   // Risk % balance per trade
input int    InpEntryMode      = 0;     // 0 = market saat leg-out close, 1 = limit retest, 2 = limit di sisi atas base SEBELUM leg-out, TP di ujung bawah base
input double InpSlZoneMult     = 0.5;   // Mode 2: SL = sisi base + mult x tinggi base + buffer
input int    InpMinBase        = 1;     // Mode 2: minimal candle base
input int    InpHourFrom       = 0;     // Mode 2: jam server mulai (pasang order)
input int    InpHourTo         = 24;    // Mode 2: jam server selesai (eksklusif)
input int    InpSkipFrom       = 0;     // Mode 2: jam server dilewati mulai (sama dgn InpSkipTo = OFF)
input int    InpSkipTo         = 0;     // Mode 2: jam server dilewati sampai (eksklusif)
input ulong  InpMagic          = 770015;

CTrade   trade;
int      hEma = INVALID_HANDLE;
datetime lastBar = 0;

int OnInit()
{
   hEma = iMA(_Symbol, _Period, InpEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(hEma == INVALID_HANDLE) return INIT_FAILED;
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFilling(ORDER_FILLING_RETURN);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason) { if(hEma != INVALID_HANDLE) IndicatorRelease(hEma); }

double Body(int i)  { return MathAbs(iClose(_Symbol,_Period,i) - iOpen(_Symbol,_Period,i)); }
double Range(int i) { return iHigh(_Symbol,_Period,i) - iLow(_Symbol,_Period,i); }
bool IsBase(int i)  { double r = Range(i); return r > 0 && Body(i) / r * 100.0 <= InpBaseBodyPct; }
bool IsImpulsive(int i) { double r = Range(i); return r > 0 && Body(i) / r >= InpImpulsiveRatio; }
bool IsUp(int i)    { return iClose(_Symbol,_Period,i) > iOpen(_Symbol,_Period,i); }

bool HasExposure()
{
   for(int k = PositionsTotal() - 1; k >= 0; k--)
      if(PositionGetSymbol(k) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic) return true;
   for(int k = OrdersTotal() - 1; k >= 0; k--)
   {
      ulong t = OrderGetTicket(k);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic) return true;
   }
   return false;
}

double CalcLot(double entry, double sl)
{
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double loss = 0;
   if(!OrderCalcProfit(sl < entry ? ORDER_TYPE_BUY : ORDER_TYPE_SELL, _Symbol, 1.0, entry, sl, loss) || loss == 0) return 0;
   double lot = risk / MathAbs(loss);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN), mx = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   lot = MathFloor(lot / step) * step;
   return MathMax(mn, MathMin(mx, lot));
}

void DeletePendings()
{
   for(int k = OrdersTotal() - 1; k >= 0; k--)
   {
      ulong t = OrderGetTicket(k);
      if(t > 0 && OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == (long)InpMagic) trade.OrderDelete(t);
   }
}

// Mode 2: bar 1.. = base terbaru, leg-in sebelumnya. Limit di sisi base yang searah leg-in, TP di ujung base satunya.
void PreBreakout()
{
   DeletePendings();
   int n = 0; double bHigh = 0, bLow = DBL_MAX;
   for(int j = 1; j <= InpMaxBase; j++)
   {
      if(!IsBase(j)) break;
      n++;
      bHigh = MathMax(bHigh, iHigh(_Symbol,_Period,j));
      bLow  = MathMin(bLow,  iLow(_Symbol,_Period,j));
   }
   if(n < InpMinBase) return;
   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(dt.hour < InpHourFrom || dt.hour >= InpHourTo) return;
   if(dt.hour >= InpSkipFrom && dt.hour < InpSkipTo) return;
   int legIn = 1 + n;
   if(!IsImpulsive(legIn)) return;
   bool down = !IsUp(legIn);
   if(down && !InpTradeSell) return;
   if(!down && !InpTradeBuy) return;
   double w = bHigh - bLow, buf = InpBufferPoints * _Point;
   if(w <= 0) return;
   if(InpUseEmaFilter)
   {
      double e[1];
      if(CopyBuffer(hEma, 0, 1, 1, e) != 1) return;
      double c1 = iClose(_Symbol,_Period,1);
      if(down && c1 > e[0]) return;
      if(!down && c1 < e[0]) return;
   }
   datetime exp = TimeCurrent() + (datetime)(InpExpiryBars * PeriodSeconds());
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(down)
   {
      double entry = NormalizeDouble(bHigh, _Digits);
      double sl = NormalizeDouble(bHigh + w * InpSlZoneMult + buf, _Digits);
      double tp = NormalizeDouble(bLow, _Digits);
      if(entry <= bid) return;
      double lot = CalcLot(entry, sl);
      if(lot > 0) trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, "DBD-pre");
   }
   else
   {
      double entry = NormalizeDouble(bLow, _Digits);
      double sl = NormalizeDouble(bLow - w * InpSlZoneMult - buf, _Digits);
      double tp = NormalizeDouble(bHigh, _Digits);
      if(entry >= ask) return;
      double lot = CalcLot(entry, sl);
      if(lot > 0) trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, "RBR-pre");
   }
}

void OnTick()
{
   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == lastBar) return;
   lastBar = bar;
   if(InpEntryMode == 2)
   {
      for(int k = PositionsTotal() - 1; k >= 0; k--)
         if(PositionGetSymbol(k) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic) return;
      PreBreakout();
      return;
   }
   if(HasExposure()) return;

   // bar 1 = leg-out, bar 2.. = base, lalu leg-in
   if(!IsImpulsive(1)) return;
   bool down = !IsUp(1);
   if(down && !InpTradeSell) return;
   if(!down && !InpTradeBuy) return;

   int n = 0; double bHigh = 0, bLow = DBL_MAX;
   for(int j = 2; j < 2 + InpMaxBase; j++)
   {
      if(!IsBase(j)) break;
      n++;
      bHigh = MathMax(bHigh, iHigh(_Symbol,_Period,j));
      bLow  = MathMin(bLow,  iLow(_Symbol,_Period,j));
   }
   if(n < 1) return;
   int legIn = 2 + n;
   if(!IsImpulsive(legIn) || IsUp(legIn) != IsUp(1)) return;

   double close1 = iClose(_Symbol,_Period,1);
   if(down && close1 >= bLow) return;
   if(!down && close1 <= bHigh) return;

   if(InpUseEmaFilter)
   {
      double e[1];
      if(CopyBuffer(hEma, 0, 1, 1, e) != 1) return;
      if(down && close1 > e[0]) return;
      if(!down && close1 < e[0]) return;
   }

   double buf = InpBufferPoints * _Point;
   datetime exp = TimeCurrent() + (datetime)(InpExpiryBars * PeriodSeconds());
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID), ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   if(down)
   {
      double sl = NormalizeDouble(bHigh + buf, _Digits);
      if(InpEntryMode == 0)
      {
         double tp = NormalizeDouble(bid - (sl - bid) * InpRR, _Digits);
         double lot = CalcLot(bid, sl);
         if(lot > 0 && sl > bid) trade.Sell(lot, _Symbol, bid, sl, tp, "DBD");
      }
      else
      {
         double entry = NormalizeDouble(bLow, _Digits);
         if(entry <= bid) return;
         double tp = NormalizeDouble(entry - (sl - entry) * InpRR, _Digits);
         double lot = CalcLot(entry, sl);
         if(lot > 0) trade.SellLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, "DBD");
      }
   }
   else
   {
      double sl = NormalizeDouble(bLow - buf, _Digits);
      if(InpEntryMode == 0)
      {
         double tp = NormalizeDouble(ask + (ask - sl) * InpRR, _Digits);
         double lot = CalcLot(ask, sl);
         if(lot > 0 && sl < ask) trade.Buy(lot, _Symbol, ask, sl, tp, "RBR");
      }
      else
      {
         double entry = NormalizeDouble(bHigh, _Digits);
         if(entry >= ask) return;
         double tp = NormalizeDouble(entry + (entry - sl) * InpRR, _Digits);
         double lot = CalcLot(entry, sl);
         if(lot > 0) trade.BuyLimit(lot, entry, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, exp, "RBR");
      }
   }
}
//+------------------------------------------------------------------+
