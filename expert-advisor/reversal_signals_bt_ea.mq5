//+------------------------------------------------------------------+
//|                                      reversal_signals_bt_ea.mq5  |
//| EA backtest untuk indikator reversal_signals (LuxAlgo port).     |
//| Membaca buffer indikator via iCustom pada bar yang sudah close,  |
//| entry market di open bar berikutnya.                             |
//| SL = ATR x mult, TP = SL x RR, opsional time-stop & reverse.     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "Backtest sinyal reversal_signals (momentum 9 / exhaustion 13)."
#property strict
#include <Trade\Trade.mqh>

enum ENUM_SIG_SET
  {
   SIG_MOM_ALL   = 0, // Momentum 9 (normal + perfect)
   SIG_MOM_PERF  = 1, // Momentum 9 perfect saja
   SIG_MOM_EARLY = 2, // Early (8 -> flip)
   SIG_EXH       = 3, // Exhaustion 13
   SIG_ALL       = 4  // Semua sinyal
  };

input ENUM_SIG_SET InpSignals   = SIG_MOM_ALL; // Sinyal yang ditrade
input bool   InpTradeBuy        = true;
input bool   InpTradeSell       = true;
input int    InpAtrPeriod       = 14;     // Periode ATR
input double InpSlAtrMult       = 1.5;    // SL (x ATR)
input double InpRR              = 1.5;    // TP = SL x RR (0 = tanpa TP)
input int    InpMaxHoldBars     = 0;      // Tutup paksa setelah N bar (0 = OFF)
input bool   InpReverseOnSignal = true;   // Tutup posisi bila sinyal berlawanan muncul
input int    InpHourFrom        = 0;      // Jam server mulai
input int    InpHourTo          = 24;     // Jam server selesai (eksklusif)
input int    InpMaxSpreadPts    = 0;      // Spread maks (points), 0 = OFF
input double InpRiskPercent     = 1.0;    // Risk % balance per trade
input ulong  InpMagic           = 770077;
input string InpIndicator       = "reversal_signals"; // Nama indikator (tanpa .ex5)

CTrade   trade;
int      hAtr = INVALID_HANDLE, hInd = INVALID_HANDLE;
datetime lastBar = 0, openBarTime = 0;

int OnInit()
  {
   hAtr = iATR(_Symbol, _Period, InpAtrPeriod);
   // display Completed supaya tidak membuat objek teks saat tester
   hInd = iCustom(_Symbol, _Period, InpIndicator,
                  0,      // InpMomDisplay  = Completed
                  false,  // InpShowSR
                  2,      // InpSRStyle
                  false,  // InpMomRisk
                  0,      // InpMomRiskStyle
                  0,      // InpExhDisplay = Completed
                  false,  // InpExhRisk
                  false,  // InpExhTarget
                  3,      // InpTradeSetup = None
                  false,  // InpWarnings
                  0,      // InpMaxBarsObj
                  8,      // InpFontSize
                  14,     // InpArrowShift
                  false, false, false, false, false, false, false);
   if(hAtr == INVALID_HANDLE || hInd == INVALID_HANDLE)
     {
      Print("Gagal membuat handle indikator/ATR");
      return INIT_FAILED;
     }
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFilling(ORDER_FILLING_IOC);
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   if(hAtr != INVALID_HANDLE) IndicatorRelease(hAtr);
   if(hInd != INVALID_HANDLE) IndicatorRelease(hInd);
  }

bool Val(const int buf, const int shift)
  {
   double v[1];
   if(CopyBuffer(hInd, buf, shift, 1, v) != 1) return false;
   return (v[0] != EMPTY_VALUE && v[0] != 0.0 && MathIsValidNumber(v[0]));
  }

// buffer: 10 bullMom, 11 bullPerfect, 12 bullEarly, 13 bearMom, 14 bearPerfect, 15 bearEarly, 16 bullExh, 17 bearExh
bool BuySignal(const int sh)
  {
   switch(InpSignals)
     {
      case SIG_MOM_ALL:   return Val(10, sh) || Val(11, sh);
      case SIG_MOM_PERF:  return Val(11, sh);
      case SIG_MOM_EARLY: return Val(12, sh);
      case SIG_EXH:       return Val(16, sh);
      default:            return Val(10, sh) || Val(11, sh) || Val(12, sh) || Val(16, sh);
     }
  }

bool SellSignal(const int sh)
  {
   switch(InpSignals)
     {
      case SIG_MOM_ALL:   return Val(13, sh) || Val(14, sh);
      case SIG_MOM_PERF:  return Val(14, sh);
      case SIG_MOM_EARLY: return Val(15, sh);
      case SIG_EXH:       return Val(17, sh);
      default:            return Val(13, sh) || Val(14, sh) || Val(15, sh) || Val(17, sh);
     }
  }

bool SelectOwn(long &type)
  {
   for(int k = PositionsTotal() - 1; k >= 0; k--)
     {
      ulong tk = PositionGetTicket(k);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      type = PositionGetInteger(POSITION_TYPE);
      return true;
     }
   return false;
  }

void CloseOwn()
  {
   for(int k = PositionsTotal() - 1; k >= 0; k--)
     {
      ulong tk = PositionGetTicket(k);
      if(tk == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) != _Symbol) continue;
      if(PositionGetInteger(POSITION_MAGIC) != (long)InpMagic) continue;
      trade.PositionClose(tk);
     }
  }

double CalcLots(const double slDist)
  {
   double risk = AccountInfoDouble(ACCOUNT_BALANCE) * InpRiskPercent / 100.0;
   double tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   if(tickVal <= 0 || tickSize <= 0 || slDist <= 0) return vmin;
   double lots = risk / (slDist / tickSize * tickVal);
   lots = MathFloor(lots / step) * step;
   return MathMax(vmin, MathMin(vmax, lots));
  }

void OnTick()
  {
   datetime bt = iTime(_Symbol, _Period, 0);
   if(bt == lastBar) return;      // proses sekali per bar baru
   lastBar = bt;

   bool buy  = InpTradeBuy  && BuySignal(1);
   bool sell = InpTradeSell && SellSignal(1);
   bool buyAny  = BuySignal(1), sellAny = SellSignal(1);

   long type;
   if(SelectOwn(type))
     {
      if(InpMaxHoldBars > 0 && openBarTime > 0 &&
         (int)((bt - openBarTime) / PeriodSeconds(_Period)) >= InpMaxHoldBars)
         CloseOwn();
      else if(InpReverseOnSignal &&
              ((type == POSITION_TYPE_BUY && sellAny) || (type == POSITION_TYPE_SELL && buyAny)))
         CloseOwn();
     }
   if(SelectOwn(type)) return;

   if(!(buy ^ sell)) return;      // tidak ada sinyal, atau bentrok

   MqlDateTime dt; TimeToStruct(TimeCurrent(), dt);
   if(dt.hour < InpHourFrom || dt.hour >= InpHourTo) return;
   if(InpMaxSpreadPts > 0 && SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) > InpMaxSpreadPts) return;

   double a[1];
   if(CopyBuffer(hAtr, 0, 1, 1, a) != 1 || a[0] <= 0) return;
   double sl = a[0] * InpSlAtrMult;
   double lots = CalcLots(sl);
   int dg = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);

   if(buy)
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      double tp = InpRR > 0 ? NormalizeDouble(ask + sl * InpRR, dg) : 0;
      if(trade.Buy(lots, _Symbol, ask, NormalizeDouble(ask - sl, dg), tp, "RVS buy"))
         openBarTime = bt;
     }
   else
     {
      double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
      double tp = InpRR > 0 ? NormalizeDouble(bid - sl * InpRR, dg) : 0;
      if(trade.Sell(lots, _Symbol, bid, NormalizeDouble(bid + sl, dg), tp, "RVS sell"))
         openBarTime = bt;
     }
  }
//+------------------------------------------------------------------+
