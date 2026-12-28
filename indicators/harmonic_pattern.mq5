//+------------------------------------------------------------------+
//|                                           harmonic_pattern.mq5   |
//|  XABCD harmonic patterns and ABCD (AB=CD): Gartley, Bat, Butterfly, Crab,         |
//|  Deep Crab, Alternate Bat, Cypher, Shark, 5-0, Stingray.         |
//|  Ratios: "Harmonic Pattern Trading: Ultimate Guide for 2025"     |
//|  (TradingView, ProjectSyndicate).                                |
//|  Deep Crab, Butterfly D, Alternate Bat, 5-0 and the CD/BC ranges |
//|  follow harmonictrader.com (Scott Carney).                       |
//|  Exceptions: Cypher measures D on the XC leg, not XA;            |
//|  Shark D is 0.886-1.13 of XA (0X in the original O-X-A-B-C).     |
//|  Stingray (Bang Rey, Edi, Aris): D = 1.272-1.414 of XA, from    |
//|  their chart examples. AB and BC ranges are assumptions.         |
//|  AB=CD and its 1.27 / 1.618 alternates (four points, no X) also  |
//|  follow harmonictrader.com. XABCD patterns take priority.        |
//|  White / Black Swan (LuxAlgo list) and 3-Drives come from        |
//|  third-party sources; no primary definition was found.           |
//|                                                                  |
//|  PRZ boxes are projected once X, A, B, C are confirmed, i.e.    |
//|  before D exists.                                                |
//|                                                                  |
//|  Pivot D is confirmed InpRight bars after it forms. The signal is |
//|  placed on that confirmation bar (never back-painted onto D).    |
//+------------------------------------------------------------------+
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 11
#property indicator_plots   11

#property indicator_label1  "Buy"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  clrLime
#property indicator_width1  2
#property indicator_label2  "Sell"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  clrRed
#property indicator_width2  2
#property indicator_label3  "SL"
#property indicator_type3   DRAW_NONE
#property indicator_label4  "TP1"
#property indicator_type4   DRAW_NONE
#property indicator_label5  "TP2"
#property indicator_type5   DRAW_NONE
#property indicator_label6  "TP3"
#property indicator_type6   DRAW_NONE
// signals at point C (InpSignalAtC): buffers 6..10
#property indicator_label7  "Buy C"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrMediumSeaGreen
#property indicator_width7  2
#property indicator_label8  "Sell C"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrMagenta
#property indicator_width8  2
#property indicator_label9  "SL C"
#property indicator_type9   DRAW_NONE
#property indicator_label10 "TP1 C"
#property indicator_type10  DRAW_NONE
#property indicator_label11 "TP2 C"
#property indicator_type11  DRAW_NONE

input group "Pivot"
input int    InpLeft          = 5;      // Pivot: bars on the left
input int    InpRight         = 3;      // Pivot: bars on the right (confirmation delay)
input int    InpMaxBars       = 3000;   // Max bars to analyze

input group "Ratio"
input double InpTolerance     = 0.05;   // Ratio tolerance (0.05 = 5%)
input bool   InpStrictBC      = false;  // Also require CD/BC projection (fewer signals)
input bool   InpStdCypherShark = true;  // Cypher & Shark: use common ratios instead of article

input group "Patterns"
input bool   InpGartley       = true;   // Gartley
input bool   InpBat           = true;   // Bat
input bool   InpButterfly     = true;   // Butterfly
input bool   InpCrab          = true;   // Crab
input bool   InpDeepCrab      = true;   // Deep Crab
input bool   InpAltBat        = true;   // Alternate Bat
input bool   InpCypher        = true;   // Cypher
input bool   InpShark         = true;   // Shark
input bool   InpFiveO         = true;   // 5-0
input bool   InpStingray      = true;   // Stingray
input bool   InpThreeDrives   = true;   // 3-Drives
input bool   InpWhiteSwan     = true;   // White Swan
input bool   InpBlackSwan     = true;   // Black Swan
input bool   InpAbcd          = true;   // AB=CD
input bool   InpAltAbcd       = true;   // Alternate AB=CD (1.27, 1.618)

input group "Signal and levels"
input bool   InpCandleConfirm = false;  // Require pin bar / engulfing at D..confirmation
input int    InpAtrPeriod     = 14;     // ATR period (SL buffer)
input double InpSlAtr         = 0.5;    // SL buffer beyond X/D (Stingray: PRZ), in ATR
input double InpTp1           = 0.382;  // TP1: retracement of AD (5-0: CD)
input double InpTp2           = 0.618;  // TP2: retracement of AD (5-0: CD)
input double InpTp3           = 1.0;    // TP3: retracement of AD (5-0: CD)

input double InpMinRR         = 1.0;    // Min reward:risk to TP1 for a signal (0 = off)

input bool   InpSignalAtC     = false;  // AB=CD: also signal at C, trading the CD leg
input color  InpCColor        = clrMagenta; // Color of the C-signal drawing

input group "PRZ (projected D zone)"
input bool   InpShowPrz       = true;   // Show PRZ boxes
input int    InpPrzBars       = 20;     // Box extension past the last bar
input bool   InpPrzFill       = false;  // Fill the box
input color  InpPrzBullColor  = clrDodgerBlue;
input color  InpPrzBearColor  = clrOrangeRed;
input bool   InpPrzLevels     = true;   // Show estimated SL/TP (gray) on projections
input bool   InpPrzAlert      = true;   // Alert when price first enters a PRZ

input group "Display"
input int    InpMaxPatterns   = 10;     // Max patterns drawn
input color  InpBullColor     = clrDodgerBlue;
input color  InpBearColor     = clrOrangeRed;
input bool   InpShowLevels    = true;   // Show SL/TP lines
input int    InpLevelBars     = 70;     // SL/TP line length (bars)

input group "Alert"
input bool   InpAlert         = true;   // Popup alert
input bool   InpPush          = false;  // Push notification (signal and PRZ)

#define PFX "HRM_"

// Which leg the CD/D ratio is measured on
#define D_OF_XA 0   // |A-D| / |XA|
#define D_OF_XC 1   // |C-D| / |XC|
#define D_OF_BC 2   // |C-D| / |BC|
#define D_OF_AB 3   // |C-D| / |AB|
// How the C ratio is measured
#define C_OF_AB 0   // |BC| / |AB|
#define C_OF_XA 1   // |XC| / |XA|

struct Pattern
{
   string name;
   double abMin, abMax;   // |AB| / |XA|
   double cMin,  cMax;
   int    cMode;
   double dMin,  dMax;
   int    dMode;
   double cdMin, cdMax;   // |CD| / |BC|, cdMax = 0: not checked
   bool   stingray;       // exact D range, SL beyond PRZ, TP on AD
   bool   abcd;           // D zone spans from dMin to the AB=CD level
   bool   four;           // four-point ABCD pattern, X is not used
   double wMin, wMax;     // 3-Drives: |XA| / |0X|, wMax = 0: no point 0
};

Pattern  g_pat[];

struct Zone
{
   string key;            // pattern + time of C, to alert only once
   string name;
   bool   bull;
   double bottom, top;
};

Zone     g_zone[];        // live projections
string   g_alerted[];

double   BuyBuf[], SellBuf[], SlBuf[], Tp1Buf[], Tp2Buf[], Tp3Buf[];
double   BuyCBuf[], SellCBuf[], SlCBuf[], Tp1CBuf[], Tp2CBuf[];

// pivot list, chronological, alternating high/low
double   g_price[];
int      g_bar[];
int      g_type[];        // +1 = high, -1 = low

int      g_processed = -1; // last closed bar already processed
int      g_drawn     = 0;  // running pattern id
int      g_cdrawn    = 0;  // running C-signal id
int      g_skipped   = 0;  // patterns drawn without a signal (reward:risk)

//+------------------------------------------------------------------+
void AddPattern(const bool on, const string name,
                const double abMin, const double abMax,
                const double cMin, const double cMax, const int cMode,
                const double dMin, const double dMax, const int dMode,
                const double cdMin = 0.0, const double cdMax = 0.0,
                const bool stingray = false, const bool abcd = false,
                const bool four = false,
                const double wMin = 0.0, const double wMax = 0.0)
{
   if(!on)
      return;
   int n = ArraySize(g_pat);
   ArrayResize(g_pat, n + 1);
   g_pat[n].name  = name;
   g_pat[n].abMin = abMin;  g_pat[n].abMax = abMax;
   g_pat[n].cMin  = cMin;   g_pat[n].cMax  = cMax;   g_pat[n].cMode = cMode;
   g_pat[n].dMin  = dMin;   g_pat[n].dMax  = dMax;   g_pat[n].dMode = dMode;
   g_pat[n].cdMin = cdMin;  g_pat[n].cdMax = cdMax;
   g_pat[n].stingray = stingray;
   g_pat[n].abcd = abcd;
   g_pat[n].four = four;
   g_pat[n].wMin = wMin;    g_pat[n].wMax = wMax;
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpLeft < 1 || InpRight < 1 || InpTolerance < 0 || InpAtrPeriod < 1)
      return INIT_PARAMETERS_INCORRECT;

   ArrayResize(g_pat, 0);
   // CD/BC ranges apply only with InpStrictBC (Shark always checks its own)
   double on = InpStrictBC ? 1.0 : 0.0;
   AddPattern(InpGartley,   "Gartley",   0.618, 0.618, 0.382, 0.886, C_OF_AB, 0.786, 0.786, D_OF_XA,
              1.272 * on, 1.618 * on);
   AddPattern(InpBat,       "Bat",       0.382, 0.500, 0.382, 0.886, C_OF_AB, 0.886, 0.886, D_OF_XA,
              1.618 * on, 2.618 * on);
   // B at 0.382 or less; no upper CD/BC limit is published, 3.618 is assumed
   AddPattern(InpAltBat,    "Alt Bat",   0.0,   0.382, 0.382, 0.886, C_OF_AB, 1.130, 1.130, D_OF_XA,
              2.000 * on, 3.618 * on);
   AddPattern(InpButterfly, "Butterfly", 0.786, 0.786, 0.382, 0.886, C_OF_AB, 1.272, 1.272, D_OF_XA,
              1.618 * on, 2.618 * on);
   AddPattern(InpCrab,      "Crab",      0.382, 0.618, 0.382, 0.886, C_OF_AB, 1.618, 1.618, D_OF_XA,
              2.240 * on, 3.618 * on);
   AddPattern(InpDeepCrab,  "Deep Crab", 0.886, 0.886, 0.382, 0.886, C_OF_AB, 1.618, 1.618, D_OF_XA,
              2.240 * on, 3.618 * on);
   if(InpStdCypherShark)
   {
      AddPattern(InpCypher, "Cypher",    0.382, 0.618, 1.272, 1.414, C_OF_XA, 0.786, 0.786, D_OF_XC);
      // B is any retracement of XA (up to 100%); CD must also be an extension of BC
      AddPattern(InpShark,  "Shark",     0.0, 1.0 / (1.0 + InpTolerance), 1.130, 1.618, C_OF_AB,
                 0.886, 1.130, D_OF_XA, 1.618, 2.240);
   }
   else
   {
      AddPattern(InpCypher, "Cypher",    0.382, 0.618, 1.272, 1.414, C_OF_AB, 0.786, 0.786, D_OF_XC);
      AddPattern(InpShark,  "Shark",     1.130, 1.618, 1.130, 1.618, C_OF_AB, 0.886, 1.130, D_OF_XA);
   }

   // 5-0: B beyond X (the 1.13 minimum is assumed), D between 50% of BC and AB=CD
   AddPattern(InpFiveO,     "5-0",       1.130, 1.618, 1.618, 2.240, C_OF_AB, 0.500, 0.500, D_OF_BC,
              0.0, 0.0, false, true);

   // AB 0.382-0.618 and BC 0.382-0.886 cover both examples (0.52; 0.58 and 0.75)
   AddPattern(InpStingray,  "Stingray",  0.382, 0.618, 0.382, 0.886, C_OF_AB, 1.272, 1.414, D_OF_XA,
              0.0, 0.0, true);

   AddPattern(InpWhiteSwan,  "White Swan", 0.382, 0.724, 2.000, 4.237, C_OF_AB, 0.236, 0.886, D_OF_XA,
              0.500, 0.886);
   AddPattern(InpBlackSwan,  "Black Swan", 1.382, 2.618, 0.236, 0.500, C_OF_AB, 1.128, 2.618, D_OF_XA,
              1.128, 2.000);
   // 3-Drives: points 0-1-A-2-B-3, where 1,A,2,B,3 are X,A,B,C,D here
   AddPattern(InpThreeDrives, "3-Drives",  1.272, 1.618, 0.618, 0.786, C_OF_AB, 1.272, 1.618, D_OF_BC,
              0.0, 0.0, false, false, false, 0.618, 0.786);

   // C retraces 0.382-0.886 of AB. CD/BC is the converging BC projection:
   // 1.13-2.618 for AB=CD, 1.618-2.24 for the alternates
   AddPattern(InpAbcd,      "AB=CD",       0, 0, 0.382, 0.886, C_OF_AB, 1.000, 1.000, D_OF_AB,
              1.130, 2.618, false, false, true);
   AddPattern(InpAltAbcd,   "AB=CD 1.27",  0, 0, 0.382, 0.886, C_OF_AB, 1.270, 1.270, D_OF_AB,
              1.618, 2.240, false, false, true);
   AddPattern(InpAltAbcd,   "AB=CD 1.618", 0, 0, 0.382, 0.886, C_OF_AB, 1.618, 1.618, D_OF_AB,
              1.618, 2.240, false, false, true);

   SetIndexBuffer(0, BuyBuf,  INDICATOR_DATA);
   SetIndexBuffer(1, SellBuf, INDICATOR_DATA);
   SetIndexBuffer(2, SlBuf,   INDICATOR_DATA);
   SetIndexBuffer(3, Tp1Buf,  INDICATOR_DATA);
   SetIndexBuffer(4, Tp2Buf,  INDICATOR_DATA);
   SetIndexBuffer(5, Tp3Buf,  INDICATOR_DATA);
   SetIndexBuffer(6,  BuyCBuf,  INDICATOR_DATA);
   SetIndexBuffer(7,  SellCBuf, INDICATOR_DATA);
   SetIndexBuffer(8,  SlCBuf,   INDICATOR_DATA);
   SetIndexBuffer(9,  Tp1CBuf,  INDICATOR_DATA);
   SetIndexBuffer(10, Tp2CBuf,  INDICATOR_DATA);
   PlotIndexSetInteger(6, PLOT_ARROW, 241);
   PlotIndexSetInteger(7, PLOT_ARROW, 242);
   PlotIndexSetInteger(6, PLOT_ARROW_SHIFT, 24);
   PlotIndexSetInteger(7, PLOT_ARROW_SHIFT, -24);
   PlotIndexSetInteger(0, PLOT_ARROW, 233);
   PlotIndexSetInteger(1, PLOT_ARROW, 234);
   PlotIndexSetInteger(0, PLOT_ARROW_SHIFT, 12);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT, -12);
   for(int p = 0; p < 11; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   IndicatorSetString(INDICATOR_SHORTNAME, "Harmonic(" + IntegerToString(InpLeft) + "," + IntegerToString(InpRight) + ")");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PFX);
}

//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   if(rates_total < InpLeft + InpRight + InpAtrPeriod + 2)
      return 0;

   bool full = (prev_calculated == 0);
   if(full)
   {
      ArrayInitialize(BuyBuf,  EMPTY_VALUE);
      ArrayInitialize(SellBuf, EMPTY_VALUE);
      ArrayInitialize(SlBuf,   EMPTY_VALUE);
      ArrayInitialize(Tp1Buf,  EMPTY_VALUE);
      ArrayInitialize(Tp2Buf,  EMPTY_VALUE);
      ArrayInitialize(Tp3Buf,  EMPTY_VALUE);
      ArrayInitialize(BuyCBuf,  EMPTY_VALUE);
      ArrayInitialize(SellCBuf, EMPTY_VALUE);
      ArrayInitialize(SlCBuf,   EMPTY_VALUE);
      ArrayInitialize(Tp1CBuf,  EMPTY_VALUE);
      ArrayInitialize(Tp2CBuf,  EMPTY_VALUE);
      g_cdrawn = 0;
      ArrayResize(g_price, 0);
      ArrayResize(g_bar, 0);
      ArrayResize(g_type, 0);
      ObjectsDeleteAll(0, PFX);
      g_drawn = 0;
      g_skipped = 0;
      g_processed = MathMax(InpLeft + InpRight, rates_total - InpMaxBars) - 1;
   }
   else
   {
      for(int i = prev_calculated; i < rates_total; i++)
      {
         BuyBuf[i] = SellBuf[i] = SlBuf[i] = Tp1Buf[i] = Tp2Buf[i] = Tp3Buf[i] = EMPTY_VALUE;
         BuyCBuf[i] = SellCBuf[i] = SlCBuf[i] = Tp1CBuf[i] = Tp2CBuf[i] = EMPTY_VALUE;
      }
   }

   bool newBar = (g_processed < rates_total - 2);

   // closed bars only
   for(int i = g_processed + 1; i <= rates_total - 2; i++)
   {
      int p = i - InpRight;   // candidate pivot confirmed by bar i
      if(p - InpLeft >= 0)
      {
         bool ph = IsPivot(high, p, 1);
         bool pl = IsPivot(low,  p, -1);

         // on an outside bar, handle the side opposite to the last pivot first
         int n = ArraySize(g_type);
         int first = (n > 0 && g_type[n - 1] == 1) ? -1 : 1;
         for(int s = 0; s < 2; s++)
         {
            int side = (s == 0) ? first : -first;
            if((side == 1 && !ph) || (side == -1 && !pl))
               continue;
            if(AddPivot(p, side == 1 ? high[p] : low[p], side))
            {
               CheckPattern(i, time, open, high, low, close, !full);
               if(InpSignalAtC)
                  CheckSignalC(i, time, high, low, close, !full);
            }
         }
      }
      g_processed = i;
   }

   if(newBar)
      UpdateProjection(time, high, low, close, rates_total);
   if(full)
   {
      PrintFormat("Harmonic: %d bars, %d pivots, %d patterns, %d without signal (R:R), %d PRZ, %d C-signals",
                  rates_total, ArraySize(g_type), g_drawn, g_skipped, ArraySize(g_zone), g_cdrawn);
      ChartRedraw();
   }
   CheckZoneTouch(high[rates_total - 1], low[rates_total - 1]);
   return rates_total;
}

//+------------------------------------------------------------------+
bool IsPivot(const double &src[], const int p, const int side)
{
   for(int k = p - InpLeft; k <= p + InpRight; k++)
   {
      if(k == p)
         continue;
      // strict on the left, non-strict on the right: equal highs give one pivot
      double diff = (src[k] - src[p]) * side;
      if(diff > 0 || (k < p && diff == 0))
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
//| Keep pivots alternating. Returns true if the last pivot changed. |
//+------------------------------------------------------------------+
bool AddPivot(const int bar, const double price, const int type)
{
   int n = ArraySize(g_type);
   if(n > 0)
   {
      if(g_bar[n - 1] == bar)
         return false;
      if(g_type[n - 1] == type)
      {
         if((price - g_price[n - 1]) * type <= 0)
            return false;       // not more extreme
         g_price[n - 1] = price;
         g_bar[n - 1]   = bar;
         return true;
      }
      if((price - g_price[n - 1]) * type <= 0)
         return false;          // a "high" below the last low (or reverse)
   }
   ArrayResize(g_price, n + 1, 1000);
   ArrayResize(g_bar,   n + 1, 1000);
   ArrayResize(g_type,  n + 1, 1000);
   g_price[n] = price;
   g_bar[n]   = bar;
   g_type[n]  = type;
   return true;
}

//+------------------------------------------------------------------+
// deviation of v from [lo,hi]; returns -1 when outside the tolerance
double RatioError(const double v, const double lo, const double hi)
{
   if(v < lo * (1.0 - InpTolerance) || v > hi * (1.0 + InpTolerance))
      return -1;
   if(v < lo) return (lo - v) / lo;
   if(v > hi) return (v - hi) / hi;
   return 0;
}

//+------------------------------------------------------------------+
//| D ratio range of pattern k. For AB=CD patterns it also reaches   |
//| the AB=CD level.                                                 |
//+------------------------------------------------------------------+
void DRange(const int k, const double ab, const double bc,
            double &lo, double &hi)
{
   lo = g_pat[k].dMin;
   hi = g_pat[k].dMax;
   if(g_pat[k].abcd && bc > 0)
   {
      lo = MathMin(lo, ab / bc);
      hi = MathMax(hi, ab / bc);
   }
}

//+------------------------------------------------------------------+
//| Price range where D must fall for pattern k (incl. tolerance).   |
//| x, a, c are mirrored by m so that XA always points up.           |
//+------------------------------------------------------------------+
bool DZone(const int k, const double x, const double a, const double b,
           const double c, const double m, double &bottom, double &top)
{
   double base = (g_pat[k].dMode == D_OF_XA) ? a : c;
   double leg  = (g_pat[k].dMode == D_OF_XA) ? a - x :
                 (g_pat[k].dMode == D_OF_XC) ? c - x :
                 (g_pat[k].dMode == D_OF_AB) ? a - b : c - b;
   if(leg <= 0)
      return false;
   double tol   = g_pat[k].stingray ? 0.0 : InpTolerance;
   double lo, hi;
   DRange(k, a - b, c - b, lo, hi);
   double near_ = base - leg * lo * (1.0 - tol);
   double far_  = base - leg * hi * (1.0 + tol);
   if(g_pat[k].cdMax > 0)
   {
      near_ = MathMin(near_, c - (c - b) * g_pat[k].cdMin * (1.0 - InpTolerance));
      far_  = MathMax(far_,  c - (c - b) * g_pat[k].cdMax * (1.0 + InpTolerance));
   }
   near_ = MathMin(near_, c);   // D has to be on the far side of C
   if(far_ >= near_)
      return false;
   bottom = MathMin(far_ * m, near_ * m);
   top    = MathMax(far_ * m, near_ * m);
   return true;
}

//+------------------------------------------------------------------+
void DrawBox(const string id, const datetime t1, const datetime t2,
             const double bottom, const double top, const string text,
             const bool bull)
{
   color clr = bull ? InpPrzBullColor : InpPrzBearColor;
   ObjectCreate(0, id + "box", OBJ_RECTANGLE, 0, t1, top, t2, bottom);
   ObjectSetInteger(0, id + "box", OBJPROP_FILL, InpPrzFill);
   ObjectSetInteger(0, id + "box", OBJPROP_BACK, true);
   ObjectSetInteger(0, id + "box", OBJPROP_WIDTH, 1);
   StyleObject(id + "box", clr);
   // label on the outer edge: below a bullish box, above a bearish one
   Text(id + "boxtxt", t2, bull ? bottom : top, text, clr,
        bull ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER);
}

//+------------------------------------------------------------------+
//| Rebuild the boxes from the last four pivots, taken as X,A,B,C.   |
//+------------------------------------------------------------------+
void UpdateProjection(const datetime &time[], const double &high[],
                      const double &low[], const double &close[],
                      const int rates_total)
{
   ObjectsDeleteAll(0, PFX + "PRZ_");
   ArrayResize(g_zone, 0);

   int n = ArraySize(g_type);
   if(n < 3)
      return;

   bool   hasX = (n >= 4);
   bool   bull = (g_type[n - 1] == 1);   // C is a high, so D will be a low
   double m    = bull ? 1.0 : -1.0;
   double x = g_price[hasX ? n - 4 : n - 3] * m, a = g_price[n - 3] * m,
          b = g_price[n - 2] * m, c = g_price[n - 1] * m;

   double xa = a - x, ab = a - b, bc = c - b;
   if(ab <= 0 || bc <= 0)
      return;

   // extremes since C (closed bars)
   int    cBar = g_bar[n - 1];
   double maxH = -DBL_MAX, minL = DBL_MAX;
   for(int i = cBar + 1; i <= rates_total - 2; i++)
   {
      maxH = MathMax(maxH, high[i]);
      minL = MathMin(minL, low[i]);
   }
   // price went past C: the structure is no longer valid
   if((bull && maxH > g_price[n - 1]) || (!bull && minL < g_price[n - 1]))
      return;

   for(int k = 0; k < ArraySize(g_pat); k++)
   {
      if(!g_pat[k].four &&
         (!hasX || xa <= 0 || RatioError(ab / xa, g_pat[k].abMin, g_pat[k].abMax) < 0))
         continue;
      if(g_pat[k].wMax > 0)
      {
         if(n < 5) continue;
         double w = g_price[n - 5] * m;
         if(w <= x || RatioError(xa / (w - x), g_pat[k].wMin, g_pat[k].wMax) < 0)
            continue;
      }
      double cr = (g_pat[k].cMode == C_OF_AB) ? bc / ab : (c - x) / xa;
      if(RatioError(cr, g_pat[k].cMin, g_pat[k].cMax) < 0)
         continue;

      double bottom, top;
      if(!DZone(k, x, a, b, c, m, bottom, top))
         continue;
      // price already broke through the far side
      if((bull && minL < bottom) || (!bull && maxH > top))
         continue;

      int z = ArraySize(g_zone);
      ArrayResize(g_zone, z + 1);
      g_zone[z].name   = (bull ? "Bullish " : "Bearish ") + g_pat[k].name;
      g_zone[z].key    = g_zone[z].name + "|" + IntegerToString((long)time[cBar]);
      g_zone[z].bull   = bull;
      g_zone[z].bottom = bottom;
      g_zone[z].top    = top;

      if(!InpShowPrz)
         continue;

      string id = PFX + "PRZ_" + IntegerToString(k) + "_";
      DrawBox(id, time[cBar], time[rates_total - 1] + InpPrzBars * PeriodSeconds(),
              bottom, top,
              "PRZ " + g_zone[z].name + "  " + DoubleToString(bottom, _Digits) +
              " - " + DoubleToString(top, _Digits), bull);

      // dotted X-A-B-C outline plus the projected leg to the box
      color clr = bull ? InpPrzBullColor : InpPrzBearColor;
      if(g_pat[k].wMax > 0)
         Line(id + "w", time[g_bar[n - 5]], g_price[n - 5],
              time[g_bar[n - 4]], g_price[n - 4], clr, 1, STYLE_DOT);
      for(int j = g_pat[k].four ? 1 : 0; j < 3; j++)
         Line(id + "leg" + IntegerToString(j), time[g_bar[n - 4 + j]], g_price[n - 4 + j],
              time[g_bar[n - 3 + j]], g_price[n - 3 + j], clr, 1, STYLE_DOT);
      Line(id + "cd", time[cBar], g_price[n - 1], time[rates_total - 1] + PeriodSeconds(),
           bull ? top : bottom, clr, 1, STYLE_DOT);

      if(!InpPrzLevels)
         continue;

      // estimates only: D is taken as the middle of the box
      double estD   = (bottom + top) / 2.0;
      double px     = g_price[n - 4 >= 0 ? n - 4 : n - 3];    // X
      double pa     = g_price[n - 3];                          // A
      double atr    = Atr(rates_total - 2, high, low, close);
      double slBase = bull ? bottom : top;                     // far edge of the box
      if(!g_pat[k].four && !g_pat[k].stingray && g_pat[k].dMode != D_OF_BC)
         slBase = bull ? MathMin(px, bottom) : MathMax(px, top);
      double tpFrom = (g_pat[k].dMode == D_OF_BC && g_pat[k].wMax == 0)
                      ? g_price[n - 1] : pa;

      double level[4];
      level[0] = bull ? slBase - InpSlAtr * atr : slBase + InpSlAtr * atr;
      level[1] = estD + (tpFrom - estD) * InpTp1;
      level[2] = estD + (tpFrom - estD) * InpTp2;
      level[3] = estD + (tpFrom - estD) * InpTp3;
      string   tag[4] = {"SL", "TP1", "TP2", "TP3"};
      datetime t1 = time[rates_total - 1];
      datetime t2 = t1 + InpPrzBars * PeriodSeconds();
      for(int j = 0; j < 4; j++)
      {
         Line(id + "lv" + IntegerToString(j), t1, level[j], t2, level[j], clrGray, 1, STYLE_DOT);
         Text(id + "lt" + IntegerToString(j), t2, level[j],
              "est " + tag[j] + " " + DoubleToString(level[j], _Digits) + " (" + g_pat[k].name + ")",
              clrGray, ANCHOR_LEFT);
      }
   }
   ChartRedraw();
}

//+------------------------------------------------------------------+
//| Runs on every tick: alert once when price reaches a zone.        |
//+------------------------------------------------------------------+
void CheckZoneTouch(const double barHigh, const double barLow)
{
   if(!InpPrzAlert)
      return;
   for(int z = 0; z < ArraySize(g_zone); z++)
   {
      if(barLow > g_zone[z].top || barHigh < g_zone[z].bottom)
         continue;

      bool done = false;
      for(int j = 0; j < ArraySize(g_alerted); j++)
         if(g_alerted[j] == g_zone[z].key)
         {
            done = true;
            break;
         }
      if(done)
         continue;

      int n = ArraySize(g_alerted);
      ArrayResize(g_alerted, n + 1, 100);
      g_alerted[n] = g_zone[z].key;

      string msg = StringFormat("%s %s: price in PRZ %s (%s - %s)", _Symbol,
                                StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7),
                                g_zone[z].name,
                                DoubleToString(g_zone[z].bottom, _Digits),
                                DoubleToString(g_zone[z].top, _Digits));
      Alert(msg);
      if(InpPush) SendNotification(msg);
   }
}

//+------------------------------------------------------------------+
bool HasCandleSignal(const int from, const int to, const bool bull,
                     const double &open[], const double &high[],
                     const double &low[], const double &close[])
{
   for(int i = MathMax(1, from); i <= to; i++)
   {
      double range = high[i] - low[i];
      if(range <= 0)
         continue;
      double body  = MathAbs(close[i] - open[i]);
      double upper = high[i] - MathMax(open[i], close[i]);
      double lower = MathMin(open[i], close[i]) - low[i];

      if(bull)
      {
         bool pin = lower >= 2.0 * body && lower >= 0.5 * range;
         bool eng = close[i] > open[i] && close[i - 1] < open[i - 1] &&
                    close[i] >= open[i - 1] && open[i] <= close[i - 1];
         if(pin || eng) return true;
      }
      else
      {
         bool pin = upper >= 2.0 * body && upper >= 0.5 * range;
         bool eng = close[i] < open[i] && close[i - 1] > open[i - 1] &&
                    close[i] <= open[i - 1] && open[i] >= close[i - 1];
         if(pin || eng) return true;
      }
   }
   return false;
}

//+------------------------------------------------------------------+
//| Average true range, computed here so that the indicator never    |
//| waits for another handle (no retry without ticks).               |
//+------------------------------------------------------------------+
double Atr(const int i, const double &high[], const double &low[],
           const double &close[])
{
   double sum = 0;
   int    cnt = 0;
   for(int k = i; k > 0 && cnt < InpAtrPeriod; k--, cnt++)
      sum += MathMax(high[k], close[k - 1]) - MathMin(low[k], close[k - 1]);
   return cnt > 0 ? sum / cnt : 0;
}

//+------------------------------------------------------------------+
void CheckPattern(const int i, const datetime &time[],
                  const double &open[], const double &high[],
                  const double &low[], const double &close[],
                  const bool live)
{
   int n = ArraySize(g_type);
   if(n < 4)
      return;

   bool   hasX = (n >= 5);
   double X = g_price[hasX ? n - 5 : n - 4], A = g_price[n - 4], B = g_price[n - 3],
          C = g_price[n - 2], D = g_price[n - 1];
   bool bull = (g_type[n - 1] == -1);   // D is a low

   // mirror bearish so both directions use the same geometry (XA goes up)
   double m  = bull ? 1.0 : -1.0;
   double x = X * m, a = A * m, b = B * m, c = C * m, d = D * m;

   double xa = a - x, ab = a - b, bc = c - b, cd = c - d;
   if(ab <= 0 || bc <= 0 || cd <= 0)
      return;
   double xc = c - x;

   int    best    = -1;
   double bestErr = DBL_MAX;
   for(int k = 0; k < ArraySize(g_pat); k++)
   {
      bool four = g_pat[k].four;
      if(!four && (!hasX || xa <= 0)) continue;

      double e1 = four ? 0.0 : RatioError(ab / xa, g_pat[k].abMin, g_pat[k].abMax);
      if(e1 < 0) continue;

      double cr = (g_pat[k].cMode == C_OF_AB) ? bc / ab : xc / xa;
      double e2 = RatioError(cr, g_pat[k].cMin, g_pat[k].cMax);
      if(e2 < 0) continue;

      if(g_pat[k].dMode == D_OF_XC && xc <= 0) continue;
      double dr = (g_pat[k].dMode == D_OF_XA) ? (a - d) / xa :
                  (g_pat[k].dMode == D_OF_XC) ? cd / xc :
                  (g_pat[k].dMode == D_OF_AB) ? cd / ab : cd / bc;
      double lo, hi;
      DRange(k, ab, bc, lo, hi);
      double e3 = RatioError(dr, lo, hi);
      if(g_pat[k].stingray && (dr < g_pat[k].dMin || dr > g_pat[k].dMax))
         e3 = -1;
      if(e3 < 0) continue;

      double e4 = 0;
      if(g_pat[k].cdMax > 0)
         e4 = RatioError(cd / bc, g_pat[k].cdMin, g_pat[k].cdMax);
      if(e4 < 0) continue;

      double e5 = 0;
      if(g_pat[k].wMax > 0)
      {
         if(n < 6) continue;
         double w = g_price[n - 6] * m;
         if(w <= x) continue;
         e5 = RatioError(xa / (w - x), g_pat[k].wMin, g_pat[k].wMax);
         if(e5 < 0) continue;
      }

      // any XABCD match outranks a plain ABCD
      double err = e1 + e2 + e3 + e4 + e5 + (four ? 10.0 : 0.0);
      if(err < bestErr)
      {
         bestErr = err;
         best    = k;
      }
   }
   if(best < 0)
      return;

   if(InpCandleConfirm && !HasCandleSignal(g_bar[n - 1], i, bull, open, high, low, close))
      return;

   double atr = Atr(i, high, low, close);

   // SL beyond whichever of X / D is further; TPs retrace AD from D.
   // Stingray and 5-0: SL beyond the far edge of the PRZ.
   bool   sting  = g_pat[best].stingray;
   bool   only4  = g_pat[best].four;
   if(only4)
      X = D;              // no X point: the stop goes beyond D
   double slBase = sting ? A - (A - X) * g_pat[best].dMax
                         : (bull ? MathMin(X, D) : MathMax(X, D));
   // in a 5-0, D ends right next to A, so its targets come from CD instead
   double tpFrom = (g_pat[best].dMode == D_OF_BC && g_pat[best].wMax == 0) ? C : A;
   // 5-0: D sits inside BC, so X is not its invalidation; use the zone edge
   double bottom, top;
   bool   hasZone = DZone(best, x, a, b, c, m, bottom, top);
   if(g_pat[best].dMode == D_OF_BC && hasZone)
      slBase = bull ? MathMin(bottom, D) : MathMax(top, D);
   double sl  = bull ? slBase - InpSlAtr * atr : slBase + InpSlAtr * atr;
   double tp1 = D + (tpFrom - D) * InpTp1;
   double tp2 = D + (tpFrom - D) * InpTp2;
   double tp3 = D + (tpFrom - D) * InpTp3;

   // the signal is late by InpRight bars: when too little is left the
   // pattern is still drawn (gray SL/TP), but without arrow, buffers and alert
   double risk   = (close[i] - sl) * m;
   double reward = (tp1 - close[i]) * m;
   bool   signal = (InpMinRR <= 0 || (risk > 0 && reward >= InpMinRR * risk));

   if(signal)
   {
      if(bull) BuyBuf[i]  = low[i];
      else     SellBuf[i] = high[i];
      SlBuf[i]  = sl;
      Tp1Buf[i] = tp1;
      Tp2Buf[i] = tp2;
      Tp3Buf[i] = tp3;
   }
   else
      g_skipped++;

   string title = (bull ? "Bullish " : "Bearish ") + g_pat[best].name;
   DrawPattern(title, bull, g_pat[best].dMode, only4, g_pat[best].wMax > 0, time, i, sl, tp1, tp2, tp3,
               signal, risk > 0 ? MathMax(0.0, reward / risk) : 0.0);

   if(InpShowPrz && InpMaxPatterns > 0 && hasZone)
      DrawBox(PFX + IntegerToString(g_drawn) + "_", time[g_bar[n - 2]], time[i],
              bottom, top, "PRZ", bull);

   // alert only for the bar that has just closed
   if(signal && live && i == ArraySize(time) - 2)
   {
      string msg = StringFormat("%s %s: %s | entry %s SL %s TP1 %s TP2 %s",
                                _Symbol, StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7), title,
                                DoubleToString(close[i], _Digits), DoubleToString(sl, _Digits),
                                DoubleToString(tp1, _Digits), DoubleToString(tp2, _Digits));
      if(InpAlert) Alert(msg);
      if(InpPush)  SendNotification(msg);
   }
}

//+------------------------------------------------------------------+
//| AB=CD: the last pivot is C. Trade the CD leg towards D.          |
//+------------------------------------------------------------------+
void CheckSignalC(const int i, const datetime &time[], const double &high[],
                  const double &low[], const double &close[], const bool live)
{
   int n = ArraySize(g_type);
   if(n < 3)
      return;

   // C is a high -> D will be lower -> sell now
   bool   sell = (g_type[n - 1] == 1);
   double dir  = sell ? -1.0 : 1.0;
   double A = g_price[n - 3], B = g_price[n - 2], C = g_price[n - 1];
   double ab = (B - A) * dir;   // AB runs the same way as CD
   double bc = (B - C) * dir;
   if(ab <= 0 || bc <= 0 || RatioError(bc / ab, 0.382, 0.886) < 0)
      return;

   double nearD = C + dir * ab * (1.0 - InpTolerance);   // near edge of the PRZ
   double fullD = C + dir * ab;                          // CD = AB

   // the PRZ must not have been reached yet
   for(int j = g_bar[n - 1] + 1; j <= i; j++)
      if((sell && low[j] <= nearD) || (!sell && high[j] >= nearD))
         return;

   double sl     = C - dir * InpSlAtr * Atr(i, high, low, close);
   double risk   = (close[i] - sl) * dir;
   double reward = (nearD - close[i]) * dir;
   if(risk <= 0 || reward <= 0 || (InpMinRR > 0 && reward < InpMinRR * risk))
      return;

   if(sell) SellCBuf[i] = high[i];
   else     BuyCBuf[i]  = low[i];
   SlCBuf[i]  = sl;
   Tp1CBuf[i] = nearD;
   Tp2CBuf[i] = fullD;

   string title = (sell ? "SELL" : "BUY") + " at C (AB=CD)";

   g_cdrawn++;
   if(g_cdrawn > InpMaxPatterns)
      ObjectsDeleteAll(0, PFX + "C" + IntegerToString(g_cdrawn - InpMaxPatterns) + "_");
   if(InpMaxPatterns > 0)
   {
      string id = PFX + "C" + IntegerToString(g_cdrawn) + "_";
      Line(id + "ab", time[g_bar[n - 3]], A, time[g_bar[n - 2]], B, InpCColor, 1, STYLE_DASH);
      Line(id + "bc", time[g_bar[n - 2]], B, time[g_bar[n - 1]], C, InpCColor, 1, STYLE_DASH);
      Text(id + "name", time[g_bar[n - 1]], C, title, InpCColor,
           sell ? ANCHOR_LOWER : ANCHOR_UPPER);

      if(InpShowLevels)
      {
         datetime t1 = time[i];
         datetime t2 = t1 + InpLevelBars * PeriodSeconds();
         double   level[3];
         level[0] = sl; level[1] = nearD; level[2] = fullD;
         string   tag[3] = {"C-SL", "C-TP1", "C-TP2"};
         for(int k = 0; k < 3; k++)
         {
            color lc = (k == 0) ? clrRed : InpCColor;
            Line(id + "lv" + IntegerToString(k), t1, level[k], t2, level[k], lc, 1, STYLE_DASHDOT);
            Text(id + "lt" + IntegerToString(k), t2, level[k],
                 tag[k] + " " + DoubleToString(level[k], _Digits), lc, ANCHOR_LEFT);
         }
      }
   }

   if(live && i == ArraySize(time) - 2)
   {
      string msg = StringFormat("%s %s: %s | entry %s SL %s TP1 %s TP2 %s",
                                _Symbol, StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7), title,
                                DoubleToString(close[i], _Digits), DoubleToString(sl, _Digits),
                                DoubleToString(nearD, _Digits), DoubleToString(fullD, _Digits));
      if(InpAlert) Alert(msg);
      if(InpPush)  SendNotification(msg);
   }
}

//+------------------------------------------------------------------+
void StyleObject(const string name, const color clr)
{
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

void Line(const string name, const datetime t1, const double p1,
          const datetime t2, const double p2, const color clr,
          const int width, const ENUM_LINE_STYLE style)
{
   ObjectCreate(0, name, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
   StyleObject(name, clr);
}

void Text(const string name, const datetime t, const double price,
          const string text, const color clr, const ENUM_ANCHOR_POINT anchor)
{
   ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   StyleObject(name, clr);
}

//+------------------------------------------------------------------+
void DrawPattern(const string title, const bool bull, const int dMode,
                 const bool four, const bool drives, const datetime &time[],
                 const int i, const double sl, const double tp1,
                 const double tp2, const double tp3, const bool signal,
                 const double rr)
{
   g_drawn++;
   if(g_drawn > InpMaxPatterns)
      ObjectsDeleteAll(0, PFX + IntegerToString(g_drawn - InpMaxPatterns) + "_");
   if(InpMaxPatterns <= 0)
      return;

   string id  = PFX + IntegerToString(g_drawn) + "_";
   color  clr = bull ? InpBullColor : InpBearColor;
   int    n   = ArraySize(g_type);

   datetime t[5];
   double   v[5];
   string   letter[5] = {"X", "A", "B", "C", "D"};
   int first = four ? 1 : 0;   // ABCD has no X
   for(int k = first; k < 5; k++)
   {
      t[k] = time[g_bar[n - 5 + k]];
      v[k] = g_price[n - 5 + k];
   }

   if(drives)
   {
      string drive[5] = {"1", "A", "2", "B", "3"};
      for(int k = 0; k < 5; k++)
         letter[k] = drive[k];
      Line(id + "w", time[g_bar[n - 6]], g_price[n - 6], t[0], v[0], clr, 2, STYLE_SOLID);
      Text(id + "pt0w", time[g_bar[n - 6]], g_price[n - 6], "0", clr,
           g_type[n - 6] == 1 ? ANCHOR_LOWER : ANCHOR_UPPER);
   }

   for(int k = first; k < 4; k++)
      Line(id + "leg" + IntegerToString(k), t[k], v[k], t[k + 1], v[k + 1], clr, 2, STYLE_SOLID);
   Line(id + "bd", t[2], v[2], t[4], v[4], clr, 1, STYLE_DOT);
   if(four)
      Line(id + "ac", t[1], v[1], t[3], v[3], clr, 1, STYLE_DOT);
   else
   {
      Line(id + "xb", t[0], v[0], t[2], v[2], clr, 1, STYLE_DOT);
      Line(id + "xd", t[0], v[0], t[4], v[4], clr, 1, STYLE_DOT);
   }

   for(int k = first; k < 5; k++)
   {
      bool isHigh = (g_type[n - 5 + k] == 1);
      Text(id + "pt" + IntegerToString(k), t[k], v[k], letter[k], clr,
           isHigh ? ANCHOR_LOWER : ANCHOR_UPPER);
   }

   // name and measured ratios, placed beyond D
   double xa = four ? 0.0 : MathAbs(v[1] - v[0]), ab = MathAbs(v[2] - v[1]);
   double cd = MathAbs(v[3] - v[4]);
   string info;
   if(four)
      info = StringFormat("%s  BC=%.3f CD/AB=%.3f CD/BC=%.3f", title,
                          MathAbs(v[3] - v[2]) / ab, cd / ab, cd / MathAbs(v[3] - v[2]));
   else
   {
      string dText = (dMode == D_OF_XA)
                     ? StringFormat("AD/XA=%.3f", MathAbs(v[1] - v[4]) / xa)
                     : (dMode == D_OF_XC)
                     ? StringFormat("CD/XC=%.3f", cd / MathAbs(v[3] - v[0]))
                     : StringFormat("CD/BC=%.3f", cd / MathAbs(v[3] - v[2]));
      info = StringFormat("%s  AB=%.3f BC=%.3f %s", title,
                          ab / xa, MathAbs(v[3] - v[2]) / ab, dText);
   }
   if(!signal)
      info += StringFormat("  [no signal R:R %.1f]", rr);
   double off = MathAbs(v[3] - v[4]) * 0.08;
   Text(id + "name", t[4], bull ? v[4] - off : v[4] + off, info, clr,
        bull ? ANCHOR_UPPER : ANCHOR_LOWER);

   if(!InpShowLevels)
      return;

   datetime t1 = time[i];
   datetime t2 = t1 + InpLevelBars * PeriodSeconds();
   double   level[4];
   level[0] = sl; level[1] = tp1; level[2] = tp2; level[3] = tp3;
   string   tag[4] = {"SL", "TP1", "TP2", "TP3"};
   for(int k = 0; k < 4; k++)
   {
      // gray: the pattern failed the reward:risk filter
      color lc = !signal ? clrGray : (k == 0) ? clrRed : clrLimeGreen;
      Line(id + "lv" + IntegerToString(k), t1, level[k], t2, level[k], lc, 1, STYLE_DASH);
      Text(id + "lt" + IntegerToString(k), t2, level[k],
           tag[k] + " " + DoubleToString(level[k], _Digits), lc, ANCHOR_LEFT);
   }
}
//+------------------------------------------------------------------+
