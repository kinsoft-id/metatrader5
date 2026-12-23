//+------------------------------------------------------------------+
//|                                          range_sr_bounce_ea.mq5  |
//| Range trading: Support/Resistance dari area sideway H1/H4.       |
//| Buy di support, Sell di resistance, "CUT" di tengah/ujung range, |
//| cut loss bila range tembus. Berdasarkan papan tulis video        |
//| Johnpaul77 (Movement / Trading Range / Normal).                  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "S/R dari area ranging di TF H1/H4, entry mantul di batas, exit di mid/ujung range."
#property strict
#include <Trade\Trade.mqh>

//--- Deteksi range
input ENUM_TIMEFRAMES InpRangeTF   = PERIOD_H1; // TF untuk mencari range (H1/H4)
input int    InpLookback      = 30;     // Jumlah bar TF range untuk mencari range
input int    InpAtrPeriod     = 14;     // Periode ATR (TF range)
input double InpMinRangeATR   = 2.0;    // Tinggi range minimal (x ATR)
input double InpMaxRangeATR   = 6.0;    // Tinggi range maksimal (x ATR) -> di atas ini bukan sideway
input int    InpMinTouches    = 2;      // Minimal sentuhan di tiap batas
input double InpTouchTolATR   = 0.25;   // Toleransi sentuhan (x ATR)
input int    InpAdxPeriod     = 14;     // Periode ADX (TF range)
input double InpMaxAdx        = 25.0;   // ADX maks (0 = filter OFF)
input int    InpMaxRangeBars  = 60;     // Range kadaluarsa setelah N bar TF range

//--- Entry (TF chart, mis. M15/M30/H1)
input bool   InpTradeBuy      = true;   // Buy di support
input bool   InpTradeSell     = true;   // Sell di resistance
input double InpEntryZonePct  = 12.0;   // Zona entry dari batas (% tinggi range)
input bool   InpNeedReject    = true;   // Wajib candle penolakan (close kembali di dalam zona + warna sesuai arah)
input int    InpMaxTrades     = 6;      // Maks trade per range (buy lagi setelah cut)
input int    InpCooldownBars  = 3;      // Jeda bar chart setelah posisi tutup

//--- Exit
input int    InpExitMode      = 2;      // 0 = TP di mid, 1 = TP di batas seberang, 2 = partial di mid + sisa ke batas seberang
input double InpPartialPct    = 50.0;   // Mode 2: % lot ditutup di mid
input bool   InpBEAfterPartial= true;   // Mode 2: SL ke breakeven setelah partial
input double InpSlBufferPct   = 15.0;   // SL = batas range -/+ (% tinggi range) -> cut loss saat range tembus
input double InpBreakBufPct   = 5.0;    // Range dianggap tembus bila close lewat batas + (% tinggi range)
input double InpMinRR         = 0.6;    // RR minimal TP pertama terhadap SL (filter entry)

//--- Strategi
input int    InpStrategy      = 0;      // 0 = bounce (mantul di S/R), 1 = breakout (ikut arah tembus range)
input double InpBoSlPct       = 30.0;   // Breakout: SL kembali ke dalam range (% tinggi range dari batas yang ditembus)
input double InpBoTpMult      = 1.0;    // Breakout: TP = batas yang ditembus +/- mult x tinggi range
input double InpBoBodyPct     = 0.0;    // Breakout: body candle penembus min (% range candle), 0 = OFF
input double InpBoBodyRH      = 0.0;    // Breakout: body candle penembus min (% tinggi range), 0 = OFF
input bool   InpBoRetest      = false;  // Breakout: tunggu retest batas yang ditembus sebelum entry
input int    InpBoRetestBars  = 12;     // Retest: batas waktu (bar chart)
input double InpBoRetestTol   = 10.0;   // Retest: toleransi sentuh batas (% tinggi range)
input int    InpBoMaxBars     = 0;      // Breakout: tutup posisi setelah N bar chart (0 = OFF)

//--- Risk
input double InpRiskPercent   = 1.0;    // Risk % balance per trade
input bool   InpDrawLines     = true;   // Gambar garis S/R & mid di chart
input ulong  InpMagic         = 770021;

CTrade   trade;
int      hAtr = INVALID_HANDLE, hAdx = INVALID_HANDLE;

bool     rangeOn      = false;
double   rSup = 0, rRes = 0, rMid = 0, rH = 0;
datetime rBorn = 0, lastRangeBar = 0, lastBar = 0, lastCloseTime = 0;
int      rTrades = 0;
ulong    partialDone = 0;   // ticket yang sudah partial
int      lastPosCount = 0;

int OnInit()
{
   hAtr = iATR(_Symbol, InpRangeTF, InpAtrPeriod);
   hAdx = iADX(_Symbol, InpRangeTF, InpAdxPeriod);
   if(hAtr == INVALID_HANDLE || hAdx == INVALID_HANDLE) return INIT_FAILED;
   if(PeriodSeconds(InpRangeTF) < PeriodSeconds(_Period))
      Print("PERINGATAN: TF range lebih kecil dari TF chart.");
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFilling(ORDER_FILLING_RETURN);
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   if(hAtr != INVALID_HANDLE) IndicatorRelease(hAtr);
   if(hAdx != INVALID_HANDLE) IndicatorRelease(hAdx);
   ObjectsDeleteAll(0, "RSR_");
}

//+------------------------------------------------------------------+
bool GetPos(ulong &ticket, long &type)
{
   for(int k = PositionsTotal() - 1; k >= 0; k--)
   {
      ulong t = PositionGetTicket(k);
      if(t > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == (long)InpMagic)
      { ticket = t; type = PositionGetInteger(POSITION_TYPE); return true; }
   }
   return false;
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

double Buf(int h, int shift)
{
   double b[1];
   return CopyBuffer(h, 0, shift, 1, b) == 1 ? b[0] : 0;
}

//+------------------------------------------------------------------+
//| Cari range sideway pada InpLookback bar TF range (bar 1..N)       |
//+------------------------------------------------------------------+
bool DetectRange(double &sup, double &res)
{
   double atr = Buf(hAtr, 1);
   if(atr <= 0) return false;
   int n = InpLookback;
   double hi[], lo[], cl[];
   ArraySetAsSeries(hi, true); ArraySetAsSeries(lo, true); ArraySetAsSeries(cl, true);
   if(CopyHigh(_Symbol, InpRangeTF, 1, n, hi) != n || CopyLow(_Symbol, InpRangeTF, 1, n, lo) != n ||
      CopyClose(_Symbol, InpRangeTF, 1, n, cl) != n) return false;
   sup = lo[ArrayMinimum(lo)];
   res = hi[ArrayMaximum(hi)];
   double h = res - sup;
   if(h < InpMinRangeATR * atr || h > InpMaxRangeATR * atr) return false;
   if(InpMaxAdx > 0 && Buf(hAdx, 1) > InpMaxAdx) return false;

   double tol = InpTouchTolATR * atr;
   int tS = 0, tR = 0;
   bool inS = false, inR = false;
   for(int i = n - 1; i >= 0; i--)   // dari bar tertua ke terbaru, hitung sentuhan terpisah
   {
      bool s = lo[i] <= sup + tol, r = hi[i] >= res - tol;
      if(s && !inS) tS++;
      if(r && !inR) tR++;
      inS = s; inR = r;
   }
   if(tS < InpMinTouches || tR < InpMinTouches) return false;
   double c = cl[0];
   return (c > sup && c < res);   // harga terakhir masih di dalam range
}

void DrawRange()
{
   if(!InpDrawLines) return;
   string names[3] = {"RSR_sup", "RSR_res", "RSR_mid"};
   double v[3] = {rSup, rRes, rMid};
   color  c[3] = {clrDodgerBlue, clrTomato, clrGray};
   for(int i = 0; i < 3; i++)
   {
      if(ObjectFind(0, names[i]) < 0) ObjectCreate(0, names[i], OBJ_HLINE, 0, 0, v[i]);
      ObjectSetDouble(0, names[i], OBJPROP_PRICE, rangeOn ? v[i] : 0);
      ObjectSetInteger(0, names[i], OBJPROP_COLOR, c[i]);
      ObjectSetInteger(0, names[i], OBJPROP_STYLE, i == 2 ? STYLE_DOT : STYLE_SOLID);
      ObjectSetInteger(0, names[i], OBJPROP_TIMEFRAMES, rangeOn ? OBJ_ALL_PERIODS : OBJ_NO_PERIODS);
   }
}

void InvalidateRange(string why)
{
   if(rangeOn) PrintFormat("Range selesai (%s) sup=%.5f res=%.5f trades=%d", why, rSup, rRes, rTrades);
   rangeOn = false;
   DrawRange();
}

//+------------------------------------------------------------------+
void ManagePosition()
{
   ulong t; long type;
   if(!GetPos(t, type)) return;
   if(InpStrategy == 1)
   {
      if(InpBoMaxBars > 0 && PositionSelectByTicket(t) &&
         TimeCurrent() - (datetime)PositionGetInteger(POSITION_TIME) > InpBoMaxBars * PeriodSeconds(_Period)) trade.PositionClose(t);
      return;
   }
   if(InpExitMode != 2 || partialDone == t) return;
   if(!PositionSelectByTicket(t)) return;
   bool buy = (type == POSITION_TYPE_BUY);
   double px = buy ? SymbolInfoDouble(_Symbol, SYMBOL_BID) : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool hit = rangeOn && (buy ? px >= rMid : px <= rMid);
   if(!hit) return;

   double vol = PositionGetDouble(POSITION_VOLUME), step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double mn = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double part = MathFloor(vol * InpPartialPct / 100.0 / step) * step;
   if(part >= mn && vol - part >= mn) trade.PositionClosePartial(t, part);
   partialDone = t;
   if(InpBEAfterPartial && PositionSelectByTicket(t))
   {
      double open = PositionGetDouble(POSITION_PRICE_OPEN), tp = PositionGetDouble(POSITION_TP);
      trade.PositionModify(t, open, tp);
   }
}

int      pendDir = 0, pendBars = 0;   // breakout menunggu retest (1 = naik, -1 = turun)
double   pendLevel = 0, pendH = 0;

bool TradeBreakout(bool up, double level, double h)
{
   if(up ? !InpTradeBuy : !InpTradeSell) return false;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double sl = up ? level - h * InpBoSlPct / 100.0 : level + h * InpBoSlPct / 100.0;
   double tp = up ? level + h * InpBoTpMult : level - h * InpBoTpMult;
   double px = up ? ask : bid;
   if(up ? (tp <= px || sl >= px) : (tp >= px || sl <= px)) return false;
   double lot = CalcLot(px, sl, up);
   if(lot <= 0) return false;
   bool ok = up ? trade.Buy(lot, _Symbol, 0, sl, tp) : trade.Sell(lot, _Symbol, 0, sl, tp);
   if(ok) rTrades++;
   return ok;
}

void OnTick()
{
   ManagePosition();

   // catat waktu posisi tutup untuk cooldown
   ulong tk; long ty;
   int pc = GetPos(tk, ty) ? 1 : 0;
   if(lastPosCount == 1 && pc == 0) lastCloseTime = TimeCurrent();
   lastPosCount = pc;

   datetime bar = iTime(_Symbol, _Period, 0);
   if(bar == lastBar) return;
   lastBar = bar;

   //--- cari/segarkan range pada bar baru TF range
   datetime rb = iTime(_Symbol, InpRangeTF, 0);
   if(rb != lastRangeBar)
   {
      lastRangeBar = rb;
      if(rangeOn && (rb - rBorn) / PeriodSeconds(InpRangeTF) > InpMaxRangeBars) InvalidateRange("kadaluarsa");
      if(!rangeOn && pc == 0)
      {
         double s, r;
         if(DetectRange(s, r))
         {
            rSup = s; rRes = r; rH = r - s; rMid = (r + s) / 2.0;
            rBorn = rb; rTrades = 0; rangeOn = true;
            PrintFormat("Range baru sup=%.5f res=%.5f mid=%.5f", rSup, rRes, rMid);
            DrawRange();
         }
      }
   }
   //--- breakout yang menunggu retest
   if(pendDir != 0)
   {
      double pc1 = iClose(_Symbol, _Period, 1), po1 = iOpen(_Symbol, _Period, 1);
      double ph1 = iHigh(_Symbol, _Period, 1),  pl1 = iLow(_Symbol, _Period, 1);
      double tol = pendH * InpBoRetestTol / 100.0, bb2 = pendH * InpBreakBufPct / 100.0;
      pendBars--;
      bool fail = (pendDir > 0) ? pc1 < pendLevel - bb2 : pc1 > pendLevel + bb2;
      if(pendBars < 0 || fail || pc > 0) pendDir = 0;
      else if(pendDir > 0 && pl1 <= pendLevel + tol && pc1 > pendLevel && pc1 > po1)
      { TradeBreakout(true, pendLevel, pendH); pendDir = 0; }
      else if(pendDir < 0 && ph1 >= pendLevel - tol && pc1 < pendLevel && pc1 < po1)
      { TradeBreakout(false, pendLevel, pendH); pendDir = 0; }
   }
   if(!rangeOn) return;

   //--- breakout: close bar chart tertutup di luar range + buffer
   double c1 = iClose(_Symbol, _Period, 1), o1 = iOpen(_Symbol, _Period, 1);
   double h1 = iHigh(_Symbol, _Period, 1),  l1 = iLow(_Symbol, _Period, 1);
   double bb = rH * InpBreakBufPct / 100.0;
   if(c1 < rSup - bb || c1 > rRes + bb)
   {
      if(InpStrategy == 1 && pc == 0)
      {
         bool up = c1 > rRes + bb;
         double body = MathAbs(c1 - o1), rng = h1 - l1;
         bool okBody = (InpBoBodyPct <= 0 || (rng > 0 && body / rng * 100.0 >= InpBoBodyPct)) &&
                       (InpBoBodyRH <= 0 || body >= rH * InpBoBodyRH / 100.0);
         if(okBody)
         {
            if(InpBoRetest) { pendDir = up ? 1 : -1; pendLevel = up ? rRes : rSup; pendH = rH; pendBars = InpBoRetestBars; }
            else TradeBreakout(up, up ? rRes : rSup, rH);
         }
      }
      InvalidateRange("breakout");
      return;
   }
   if(InpStrategy == 1) return;

   if(pc == 1 || rTrades >= InpMaxTrades) return;
   if(TimeCurrent() - lastCloseTime < InpCooldownBars * PeriodSeconds(_Period)) return;

   double zone = rH * InpEntryZonePct / 100.0, buf = rH * InpSlBufferPct / 100.0;
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK), bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   //--- BUY di support
   if(InpTradeBuy && l1 <= rSup + zone && c1 > rSup && (!InpNeedReject || (c1 > o1 && c1 <= rSup + zone * 2.0)))
   {
      double sl = rSup - buf;
      double tp1 = (InpExitMode == 0) ? rMid : rRes;
      double firstTp = (InpExitMode == 1) ? rRes : rMid;
      if((firstTp - ask) / (ask - sl) >= InpMinRR && ask < rMid)
      {
         double lot = CalcLot(ask, sl, true);
         if(lot > 0 && trade.Buy(lot, _Symbol, 0, sl, tp1)) { rTrades++; partialDone = 0; }
      }
      return;
   }
   //--- SELL di resistance
   if(InpTradeSell && h1 >= rRes - zone && c1 < rRes && (!InpNeedReject || (c1 < o1 && c1 >= rRes - zone * 2.0)))
   {
      double sl = rRes + buf;
      double tp1 = (InpExitMode == 0) ? rMid : rSup;
      double firstTp = (InpExitMode == 1) ? rSup : rMid;
      if((bid - firstTp) / (sl - bid) >= InpMinRR && bid > rMid)
      {
         double lot = CalcLot(bid, sl, false);
         if(lot > 0 && trade.Sell(lot, _Symbol, 0, sl, tp1)) { rTrades++; partialDone = 0; }
      }
   }
}
//+------------------------------------------------------------------+
