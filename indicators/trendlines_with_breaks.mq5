//+------------------------------------------------------------------+
//| trendlines_with_breaks.mq5                                       |
//| Trendlines with Breaks                                           |
//| Konversi dari Pine Script v5 © LuxAlgo                           |
//| CC BY-NC-SA 4.0                                                  |
//| https://creativecommons.org/licenses/by-nc-sa/4.0/               |
//+------------------------------------------------------------------+
#property copyright "LuxAlgo — CC BY-NC-SA 4.0"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.10"
#property description "Trendlines with Breaks [LuxAlgo]."
#property description "Short, Intermediate, dan Long-Term trendline."
#property indicator_chart_window
#property indicator_buffers 51
#property indicator_plots   18

#define LEVELS      3
#define LINE_PLOTS  6    // plot per level: 2 upper, 2 lower, 2 panah
#define CALC_BUFS   11   // buffer state per level

enum ENUM_SLOPE_METHOD
{
   SLOPE_ATR,     // Atr
   SLOPE_STDEV,   // Stdev
   SLOPE_LINREG   // Linreg
};

input group "Short-Term (garis dotted)"
input bool InpShowShort = true; // Tampilkan Short-Term
input int  InpShortLen  = 13;    // Short-Term Swing Lookback

input group "Intermediate-Term (garis dashed)"
input bool InpShowMid = true; // Tampilkan Intermediate-Term
input int  InpMidLen  = 21;   // Intermediate-Term Swing Lookback

input group "Long-Term (garis solid)"
input bool InpShowLong = true; // Tampilkan Long-Term
input int  InpLongLen  = 34;   // Long-Term Swing Lookback

input group "Slope"
input double            InpMult      = 1.0;       // Slope
input ENUM_SLOPE_METHOD InpMethod    = SLOPE_ATR; // Slope Calculation Method
input bool              InpBackpaint = true;      // Backpaint (geser tampilan ke masa lalu)

input group "Style"
input color InpUpColor   = clrTeal; // Up Trendline Color
input color InpDnColor   = clrRed;  // Down Trendline Color
input bool  InpShowExt   = true;    // Show Extended Lines
input int   InpLabelBars = 0;     // Label break pada N bar terakhir (0 = tanpa label)

input group "Alerts"
input bool InpAlerts = false; // Alert saat bar tutup

struct TrendLevel
{
   bool   show;
   int    len;
   string tag;    // S, I, L pada label break dan nama objek
   string name;   // dipakai pada plot dan alert
   // Plot
   double upA[], upB[], loA[], loB[], brkUp[], brkDn[];
   // State per bar (setara variabel "var" di Pine)
   double upper[], lower[], slopePh[], slopePl[], upos[], dnos[];
   double lastPh[], lastPl[], cntPh[], cntPl[], atr[];
};

TrendLevel g_lv[LEVELS];

datetime g_lastBarTime = 0;
string   g_prefix;

//+------------------------------------------------------------------+
void SetupPlot(const int plot, const string label, const ENUM_DRAW_TYPE type,
               const bool show, const color clr, const ENUM_LINE_STYLE style, const int width)
{
   PlotIndexSetString(plot, PLOT_LABEL, label);
   PlotIndexSetInteger(plot, PLOT_DRAW_TYPE, show ? type : DRAW_NONE);
   PlotIndexSetInteger(plot, PLOT_LINE_COLOR, 0, clr);
   PlotIndexSetInteger(plot, PLOT_LINE_STYLE, style);
   PlotIndexSetInteger(plot, PLOT_LINE_WIDTH, width);
   PlotIndexSetDouble(plot, PLOT_EMPTY_VALUE, EMPTY_VALUE);
}

//+------------------------------------------------------------------+
// Style putus-putus di MT5 hanya berlaku untuk tebal garis 1.
ENUM_LINE_STYLE LevelStyle(const int k)
{
   return (k == 0) ? STYLE_DOT : (k == 1 ? STYLE_DASH : STYLE_SOLID);
}

int LevelWidth(const int k)
{
   return (k == 2) ? 2 : 1;
}

//+------------------------------------------------------------------+
void SetupLevel(const int k, const bool show, const int len,
                const string tag, const string name)
{
   g_lv[k].show = show;
   g_lv[k].len  = len;
   g_lv[k].tag  = tag;
   g_lv[k].name = name;

   int d = k * LINE_PLOTS;                          // buffer plot
   int c = LEVELS * LINE_PLOTS + k * CALC_BUFS;     // buffer state

   SetIndexBuffer(d + 0, g_lv[k].upA,   INDICATOR_DATA);
   SetIndexBuffer(d + 1, g_lv[k].upB,   INDICATOR_DATA);
   SetIndexBuffer(d + 2, g_lv[k].loA,   INDICATOR_DATA);
   SetIndexBuffer(d + 3, g_lv[k].loB,   INDICATOR_DATA);
   SetIndexBuffer(d + 4, g_lv[k].brkUp, INDICATOR_DATA);
   SetIndexBuffer(d + 5, g_lv[k].brkDn, INDICATOR_DATA);

   SetIndexBuffer(c + 0,  g_lv[k].upper,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 1,  g_lv[k].lower,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 2,  g_lv[k].slopePh, INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 3,  g_lv[k].slopePl, INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 4,  g_lv[k].upos,    INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 5,  g_lv[k].dnos,    INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 6,  g_lv[k].lastPh,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 7,  g_lv[k].lastPl,  INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 8,  g_lv[k].cntPh,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 9,  g_lv[k].cntPl,   INDICATOR_CALCULATIONS);
   SetIndexBuffer(c + 10, g_lv[k].atr,     INDICATOR_CALCULATIONS);

   ENUM_LINE_STYLE st = LevelStyle(k);
   int             w  = LevelWidth(k);

   SetupPlot(d + 0, name + " Upper", DRAW_LINE, show, InpUpColor, st, w);
   SetupPlot(d + 1, name + " Upper", DRAW_LINE, show, InpUpColor, st, w);
   SetupPlot(d + 2, name + " Lower", DRAW_LINE, show, InpDnColor, st, w);
   SetupPlot(d + 3, name + " Lower", DRAW_LINE, show, InpDnColor, st, w);
   SetupPlot(d + 4, name + " Upper Break", DRAW_ARROW, show, InpUpColor, STYLE_SOLID, k + 1);
   SetupPlot(d + 5, name + " Lower Break", DRAW_ARROW, show, InpDnColor, STYLE_SOLID, k + 1);

   PlotIndexSetInteger(d + 4, PLOT_ARROW, 233);
   PlotIndexSetInteger(d + 5, PLOT_ARROW, 234);
   PlotIndexSetInteger(d + 4, PLOT_ARROW_SHIFT, 10);
   PlotIndexSetInteger(d + 5, PLOT_ARROW_SHIFT, -10);
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpShortLen < 1 || InpMidLen < 1 || InpLongLen < 1 || InpMult < 0.0)
      return INIT_PARAMETERS_INCORRECT;

   SetupLevel(0, InpShowShort, InpShortLen, "S", "Short");
   SetupLevel(1, InpShowMid,   InpMidLen,   "I", "Intermediate");
   SetupLevel(2, InpShowLong,  InpLongLen,  "L", "Long");

   g_prefix = StringFormat("TLB_%I64d_%d_%d_%d_%d_%d_", (long)ChartID(), InpShortLen,
                           InpMidLen, InpLongLen, (int)InpMethod, (int)InpBackpaint);

   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME,
                      StringFormat("Trendlines with Breaks (%d, %d, %d)",
                                   InpShortLen, InpMidLen, InpLongLen));
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, g_prefix);
}

//+------------------------------------------------------------------+
// Setara ta.pivothigh: pivot ada di bar i - len, terkonfirmasi di bar i.
bool IsPivotHigh(const double &high[], const int i, const int len)
{
   if(i < 2 * len)
      return false;
   int p = i - len;
   for(int k = 1; k <= len; k++)
      if(high[p - k] > high[p] || high[p + k] >= high[p])
         return false;
   return true;
}

//+------------------------------------------------------------------+
bool IsPivotLow(const double &low[], const int i, const int len)
{
   if(i < 2 * len)
      return false;
   int p = i - len;
   for(int k = 1; k <= len; k++)
      if(low[p - k] < low[p] || low[p + k] <= low[p])
         return false;
   return true;
}

//+------------------------------------------------------------------+
// Setara ta.atr (RMA Wilder). Berbeda dengan iATR bawaan MT5 yang memakai SMA.
void UpdateAtr(double &atr[], const int len, const double &high[], const double &low[],
               const double &close[], const int i)
{
   double tr = high[i] - low[i];
   if(i > 0)
      tr = MathMax(tr, MathMax(MathAbs(high[i] - close[i - 1]),
                               MathAbs(low[i] - close[i - 1])));

   if(i < len)   // seed: rata-rata berjalan sampai len bar
      atr[i] = (i == 0) ? tr : (atr[i - 1] * i + tr) / (i + 1);
   else
      atr[i] = (atr[i - 1] * (len - 1) + tr) / len;
}

//+------------------------------------------------------------------+
double SlopeAt(const double &close[], const int i, const int len, const double atr)
{
   if(InpMethod == SLOPE_ATR)
      return atr / len * InpMult;

   if(i < len - 1)
      return 0.0;

   int    start = i - len + 1;
   double mean  = 0.0;
   for(int k = start; k <= i; k++)
      mean += close[k];
   mean /= len;

   if(InpMethod == SLOPE_STDEV)
   {
      double sum = 0.0;
      for(int k = start; k <= i; k++)
         sum += (close[k] - mean) * (close[k] - mean);
      return MathSqrt(sum / len) / len * InpMult;
   }

   // Linreg: |cov(close, n)| / var(n) / 2
   double midX = (len - 1) / 2.0;
   double cov  = 0.0, var_ = 0.0;
   for(int k = 0; k < len; k++)
   {
      double dx = k - midX;
      cov  += dx * (close[start + k] - mean);
      var_ += dx * dx;
   }
   return (var_ > 0.0) ? MathAbs(cov / var_) / 2.0 * InpMult : 0.0;
}

//+------------------------------------------------------------------+
void SetLabel(const string name, const bool show, const datetime t,
              const double price, const string text, const color clr, const ENUM_ANCHOR_POINT anchor)
{
   if(!show)
   {
      ObjectDelete(0, name);
      return;
   }
   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
      ObjectSetString(0, name, OBJPROP_TEXT, text);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectMove(0, name, 0, t, price);
}

//+------------------------------------------------------------------+
// Garis yang diperpanjang dari pivot terakhir. x1 = bar awal pada chart.
void SetExtLine(const string name, const datetime &time[], const int total,
                const int x1, const double y1, const double y2, const color clr,
                const ENUM_LINE_STYLE style, const int width)
{
   datetime t1 = time[x1];
   datetime t2 = (x1 + 1 < total) ? time[x1 + 1] : t1 + PeriodSeconds();

   if(ObjectFind(0, name) < 0)
   {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, y1, t2, y2);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_STYLE, style);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
   ObjectMove(0, name, 0, t1, y1);
   ObjectMove(0, name, 1, t2, y2);
}

//+------------------------------------------------------------------+
// Hitung satu level pada bar i.
void CalcBar(TrendLevel &lv, const int k, const int i, const int total,
             const datetime &time[], const double &high[], const double &low[],
             const double &close[])
{
   int len = lv.len;
   int off = InpBackpaint ? len : 0;

   UpdateAtr(lv.atr, len, high, low, close, i);

   lv.upA[i] = lv.upB[i] = lv.loA[i] = lv.loB[i] = EMPTY_VALUE;
   lv.brkUp[i] = lv.brkDn[i] = EMPTY_VALUE;

   bool ph = IsPivotHigh(high, i, len);
   bool pl = IsPivotLow(low, i, len);
   double slope = SlopeAt(close, i, len, lv.atr[i]);

   bool first = (i == 0);
   lv.slopePh[i] = ph ? slope : (first ? 0.0 : lv.slopePh[i - 1]);
   lv.slopePl[i] = pl ? slope : (first ? 0.0 : lv.slopePl[i - 1]);
   lv.upper[i]   = ph ? high[i - len] : (first ? 0.0 : lv.upper[i - 1] - lv.slopePh[i]);
   lv.lower[i]   = pl ? low[i - len]  : (first ? 0.0 : lv.lower[i - 1] + lv.slopePl[i]);
   lv.cntPh[i]   = (first ? 0.0 : lv.cntPh[i - 1]) + (ph ? 1 : 0);
   lv.cntPl[i]   = (first ? 0.0 : lv.cntPl[i - 1]) + (pl ? 1 : 0);
   lv.lastPh[i]  = ph ? i : (first ? -1.0 : lv.lastPh[i - 1]);
   lv.lastPl[i]  = pl ? i : (first ? -1.0 : lv.lastPl[i - 1]);

   bool hasPh = (lv.cntPh[i] > 0);
   bool hasPl = (lv.cntPl[i] > 0);
   double prevUpos = first ? 0.0 : lv.upos[i - 1];
   double prevDnos = first ? 0.0 : lv.dnos[i - 1];

   lv.upos[i] = (ph || !hasPh) ? 0.0
                : (close[i] > lv.upper[i] - lv.slopePh[i] * len ? 1.0 : prevUpos);
   lv.dnos[i] = (pl || !hasPl) ? 0.0
                : (close[i] < lv.lower[i] + lv.slopePl[i] * len ? 1.0 : prevDnos);

   // Trendline (digeser ke kiri sejauh "off" bila backpaint)
   int x = i - off;
   if(x >= 0)
   {
      if(hasPh)
      {
         double v = InpBackpaint ? lv.upper[i] : lv.upper[i] - lv.slopePh[i] * len;
         bool odd = ((int)lv.cntPh[i] % 2 == 1);
         lv.upA[x] = odd ? v : EMPTY_VALUE;
         lv.upB[x] = odd ? EMPTY_VALUE : v;
      }
      if(hasPl)
      {
         double v = InpBackpaint ? lv.lower[i] : lv.lower[i] + lv.slopePl[i] * len;
         bool odd = ((int)lv.cntPl[i] % 2 == 1);
         lv.loA[x] = odd ? v : EMPTY_VALUE;
         lv.loB[x] = odd ? EMPTY_VALUE : v;
      }
   }

   // Breakout
   bool brkUp = (lv.upos[i] > prevUpos);
   bool brkDn = (lv.dnos[i] > prevDnos);
   if(brkUp)
      lv.brkUp[i] = low[i];
   if(brkDn)
      lv.brkDn[i] = high[i];

   if(lv.show && InpLabelBars > 0 && i >= total - InpLabelBars)
   {
      // Label tiap level diberi jarak berbeda supaya tidak bertumpuk
      double gap = lv.atr[i] * (0.6 + 0.8 * k);
      string id  = lv.tag + IntegerToString((long)time[i]);
      SetLabel(g_prefix + "U" + id, brkUp, time[i], low[i] - gap,
               "B-" + lv.tag, InpUpColor, ANCHOR_UPPER);
      SetLabel(g_prefix + "D" + id, brkDn, time[i], high[i] + gap,
               "B-" + lv.tag, InpDnColor, ANCHOR_LOWER);
   }
}

//+------------------------------------------------------------------+
void UpdateExtLines(TrendLevel &lv, const int k, const int total, const datetime &time[])
{
   if(!InpShowExt || !lv.show)
      return;

   int len  = lv.len;
   int off  = InpBackpaint ? len : 0;
   int last = total - 1;

   string nameUp = g_prefix + "extUp" + lv.tag;
   string nameDn = g_prefix + "extDn" + lv.tag;

   int iph = (int)lv.lastPh[last];
   if(iph >= 0)
   {
      double s  = lv.slopePh[iph];
      double y1 = InpBackpaint ? lv.upper[iph] : lv.upper[iph] - s * len;
      SetExtLine(nameUp, time, total, iph - off, y1, y1 - s, InpUpColor,
                 LevelStyle(k), LevelWidth(k));
   }
   else
      ObjectDelete(0, nameUp);

   int ipl = (int)lv.lastPl[last];
   if(ipl >= 0)
   {
      double s  = lv.slopePl[ipl];
      double y1 = InpBackpaint ? lv.lower[ipl] : lv.lower[ipl] + s * len;
      SetExtLine(nameDn, time, total, ipl - off, y1, y1 + s, InpDnColor,
                 LevelStyle(k), LevelWidth(k));
   }
   else
      ObjectDelete(0, nameDn);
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
   if(rates_total < 2)
      return 0;

   int start = prev_calculated - 1;
   if(prev_calculated <= 0)
   {
      start = 0;
      g_lastBarTime = 0;
      ObjectsDeleteAll(0, g_prefix);
   }

   for(int k = 0; k < LEVELS; k++)
   {
      for(int i = start; i < rates_total; i++)
         CalcBar(g_lv[k], k, i, rates_total, time, high, low, close);
      UpdateExtLines(g_lv[k], k, rates_total, time);
   }

   // Alert sekali per bar, berdasarkan bar yang baru saja tutup
   int last = rates_total - 1;
   if(time[last] != g_lastBarTime)
   {
      if(InpAlerts && g_lastBarTime != 0 && prev_calculated > 0)
      {
         string head = _Symbol + " " + StringSubstr(EnumToString((ENUM_TIMEFRAMES)_Period), 7);
         for(int k = 0; k < LEVELS; k++)
         {
            if(!g_lv[k].show)
               continue;
            if(g_lv[k].brkUp[last - 1] != EMPTY_VALUE)
               Alert(head, " ", g_lv[k].name,
                     ": Upward Breakout - price broke the down-trendline upward");
            if(g_lv[k].brkDn[last - 1] != EMPTY_VALUE)
               Alert(head, " ", g_lv[k].name,
                     ": Downward Breakout - price broke the up-trendline downward");
         }
      }
      g_lastBarTime = time[last];
   }

   return rates_total;
}
//+------------------------------------------------------------------+
