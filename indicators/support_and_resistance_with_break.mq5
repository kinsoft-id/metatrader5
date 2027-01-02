//+------------------------------------------------------------------+
//| support_and_resistance_with_break.mq5                            |
//| Support and Resistance Levels with Breaks                        |
//| Konversi dari Pine Script v4 © LuxAlgo                           |
//| CC BY-NC-SA 4.0                                                  |
//| https://creativecommons.org/licenses/by-nc-sa/4.0/               |
//+------------------------------------------------------------------+
#property copyright "LuxAlgo — CC BY-NC-SA 4.0"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.10"
#property description "Support and Resistance Levels with Breaks [LuxAlgo]."
#property description "Pivot SnR short/intermediate/long-term, label B, Bull Wick, dan Bear Wick."
#property indicator_chart_window
#property indicator_buffers 8
#property indicator_plots   8

#property indicator_label1  "Short Resistance"
#property indicator_type1   DRAW_LINE
#property indicator_color1  clrRed
#property indicator_style1  STYLE_DOT
#property indicator_width1  1

#property indicator_label2  "Short Support"
#property indicator_type2   DRAW_LINE
#property indicator_color2  C'35,61,238'
#property indicator_style2  STYLE_DOT
#property indicator_width2  1

#property indicator_label3  "Intermediate Resistance"
#property indicator_type3   DRAW_LINE
#property indicator_color3  clrRed
#property indicator_style3  STYLE_DASH
#property indicator_width3  1

#property indicator_label4  "Intermediate Support"
#property indicator_type4   DRAW_LINE
#property indicator_color4  C'35,61,238'
#property indicator_style4  STYLE_DASH
#property indicator_width4  1

#property indicator_label5  "Long Resistance"
#property indicator_type5   DRAW_LINE
#property indicator_color5  clrRed
#property indicator_style5  STYLE_SOLID
#property indicator_width5  3

#property indicator_label6  "Long Support"
#property indicator_type6   DRAW_LINE
#property indicator_color6  C'35,61,238'
#property indicator_style6  STYLE_SOLID
#property indicator_width6  3

#property indicator_label7  "Bullish Break"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  clrLimeGreen
#property indicator_width7  2

#property indicator_label8  "Bearish Break"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  clrRed
#property indicator_width8  2

input group "Short-Term SnR (garis dotted)"
input bool InpShowShort    = true;  // Tampilkan Short-Term
input int  InpShortBars    = 5;     // Short-Term Bars (kiri & kanan)

input group "Intermediate-Term SnR (garis dashed)"
input bool InpShowMid      = true;  // Tampilkan Intermediate-Term
input int  InpMidBars      = 13;    // Intermediate-Term Bars (kiri & kanan)

input group "Long-Term SnR (garis solid)"
input bool InpShowLong     = true;  // Tampilkan Long-Term
input int  InpLongBars     = 34;    // Long-Term Bars (kiri & kanan)

input group "Breaks (Intermediate & Long-Term)"
input bool InpShowBreaks   = true;  // Show Breaks
input int  InpVolumeThresh = 20;    // Volume Threshold
input int  InpLabelBars    = 0;     // Break Label Bars (0 = semua)

input group "Alerts"
input bool InpAlerts       = false; // Alert saat bar tutup

#define EMA_SHORT 5
#define EMA_LONG  10
#define LEVELS    3
#define FIRST_BREAK_LEVEL 1   // breaks hanya intermediate & long-term

const double ALPHA_SHORT = 2.0 / (EMA_SHORT + 1.0);
const double ALPHA_LONG  = 2.0 / (EMA_LONG + 1.0);

struct SnrLevel
{
   bool   show;
   int    bars;      // left bars = right bars
   string tag;       // S, I, L pada label break
   string name;      // dipakai pada alert
   double highUse[];
   double lowUse[];
};

SnrLevel g_levels[LEVELS];

double g_resShort[];
double g_supShort[];
double g_resMid[];
double g_supMid[];
double g_resLong[];
double g_supLong[];
double g_bullArr[];
double g_bearArr[];
double g_osc[];

double   g_ema5At1     = EMPTY_VALUE;
double   g_ema10At1    = EMPTY_VALUE;
datetime g_lastBarTime = 0;
int      g_builtBars   = 0;
long     g_liveSig     = 0;

// Mask: bit ke-i = level ke-i (0 short, 1 intermediate, 2 long).
struct BarSignal
{
   int  resBreak;
   int  supBreak;
   bool bullWick;
   bool bearWick;
   int  resAlert;
   int  supAlert;
};

//+------------------------------------------------------------------+
string Prefix()
{
   return StringFormat("SNRBrk_%I64d_%d_%d_%d_",
                       (long)ChartID(), InpShortBars, InpMidBars, InpLongBars);
}

//+------------------------------------------------------------------+
void SetupLevel(const int i, const bool show, const int bars,
                const string tag, const string name)
{
   g_levels[i].show = show;
   g_levels[i].bars = MathMax(1, bars);
   g_levels[i].tag = tag;
   g_levels[i].name = name;
}

//+------------------------------------------------------------------+
string MaskTags(const int mask)
{
   string out = "";
   for(int i = 0; i < LEVELS; i++)
   {
      if((mask & (1 << i)) == 0)
         continue;
      if(out != "")
         out += "/";
      out += g_levels[i].tag;
   }
   return out;
}

//+------------------------------------------------------------------+
bool ResizeSeries(double &arr[], const int n)
{
   if(ArrayResize(arr, n) < n)
      return false;
   ArraySetAsSeries(arr, true);
   return true;
}

//+------------------------------------------------------------------+
bool HasValue(const double v)
{
   return (v != EMPTY_VALUE);
}

//+------------------------------------------------------------------+
// Pivot high: high di center lebih tinggi dari left bar di kiri
// dan right bar di kanan. Index 0 = bar sekarang.
bool IsPivotHigh(const int center, const int left, const int right,
                 const double &high[], const int rates)
{
   if(center < right || center + left >= rates)
      return false;

   const double v = high[center];
   for(int k = 1; k <= left; k++)
   {
      if(high[center + k] >= v)
         return false;
   }
   for(int k = 1; k <= right; k++)
   {
      if(high[center - k] >= v)
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
bool IsPivotLow(const int center, const int left, const int right,
                const double &low[], const int rates)
{
   if(center < right || center + left >= rates)
      return false;

   const double v = low[center];
   for(int k = 1; k <= left; k++)
   {
      if(low[center + k] <= v)
         return false;
   }
   for(int k = 1; k <= right; k++)
   {
      if(low[center - k] <= v)
         return false;
   }
   return true;
}

//+------------------------------------------------------------------+
// highUsePivot = fixnan(pivothigh(left, right)[1])
// Nilai pivot baru masuk satu bar setelah konfirmasi, lalu ditahan.
void BuildHeldLevel(const int rates, const int left, const int right,
                    const double &price[], const bool isHigh, double &held[])
{
   double last = 0.0;
   bool   hasLast = false;
   double prevRaw = 0.0;
   bool   hasPrevRaw = false;

   for(int t = rates - 1; t >= 0; t--)
   {
      if(hasPrevRaw)
      {
         last = prevRaw;
         hasLast = true;
      }
      held[t] = hasLast ? last : EMPTY_VALUE;

      const int center = t + right;
      hasPrevRaw = false;
      if(center < rates)
      {
         const bool pivot = isHigh
                            ? IsPivotHigh(center, left, right, price, rates)
                            : IsPivotLow(center, left, right, price, rates);
         if(pivot)
         {
            prevRaw = price[center];
            hasPrevRaw = true;
         }
      }
   }
}

//+------------------------------------------------------------------+
// osc = 100 * (ema(volume, 5) - ema(volume, 10)) / ema(volume, 10)
// EMA di-seed dengan SMA, sama seperti ema() Pine.
void BuildOsc(const int rates, const long &tickVolume[])
{
   double sum5 = 0.0;
   double sum10 = 0.0;
   int    n5 = 0;
   int    n10 = 0;
   double ema5 = 0.0;
   double ema10 = 0.0;
   bool   seed5 = false;
   bool   seed10 = false;

   g_ema5At1 = EMPTY_VALUE;
   g_ema10At1 = EMPTY_VALUE;

   for(int t = rates - 1; t >= 0; t--)
   {
      const double v = (double)tickVolume[t];

      if(!seed5)
      {
         sum5 += v;
         n5++;
         if(n5 == EMA_SHORT)
         {
            ema5 = sum5 / EMA_SHORT;
            seed5 = true;
         }
      }
      else
         ema5 = ALPHA_SHORT * v + (1.0 - ALPHA_SHORT) * ema5;

      if(!seed10)
      {
         sum10 += v;
         n10++;
         if(n10 == EMA_LONG)
         {
            ema10 = sum10 / EMA_LONG;
            seed10 = true;
         }
      }
      else
         ema10 = ALPHA_LONG * v + (1.0 - ALPHA_LONG) * ema10;

      if(seed5 && seed10 && ema10 != 0.0)
         g_osc[t] = 100.0 * (ema5 - ema10) / ema10;
      else
         g_osc[t] = EMPTY_VALUE;

      if(t == 1)
      {
         g_ema5At1 = seed5 ? ema5 : EMPTY_VALUE;
         g_ema10At1 = seed10 ? ema10 : EMPTY_VALUE;
      }
   }
}

//+------------------------------------------------------------------+
void UpdateOscAtZero(const long &tickVolume[])
{
   if(!HasValue(g_ema5At1) || !HasValue(g_ema10At1))
   {
      g_osc[0] = EMPTY_VALUE;
      return;
   }

   const double v = (double)tickVolume[0];
   const double ema5 = ALPHA_SHORT * v + (1.0 - ALPHA_SHORT) * g_ema5At1;
   const double ema10 = ALPHA_LONG * v + (1.0 - ALPHA_LONG) * g_ema10At1;
   g_osc[0] = (ema10 != 0.0) ? 100.0 * (ema5 - ema10) / ema10 : EMPTY_VALUE;
}

//+------------------------------------------------------------------+
bool CrossOver(const int t, const double &src[], const double &level[])
{
   if(!HasValue(level[t]) || !HasValue(level[t + 1]))
      return false;
   return (src[t] > level[t] && src[t + 1] <= level[t + 1]);
}

//+------------------------------------------------------------------+
bool CrossUnder(const int t, const double &src[], const double &level[])
{
   if(!HasValue(level[t]) || !HasValue(level[t + 1]))
      return false;
   return (src[t] < level[t] && src[t + 1] >= level[t + 1]);
}

//+------------------------------------------------------------------+
void EvalBar(const int t,
             const double &open[], const double &high[], const double &low[],
             const double &close[], BarSignal &sig)
{
   sig.resBreak = 0;
   sig.supBreak = 0;
   sig.bullWick = false;
   sig.bearWick = false;
   sig.resAlert = 0;
   sig.supAlert = 0;

   const bool bullWick = (open[t] - low[t]) > (close[t] - open[t]);
   const bool bearWick = (open[t] - close[t]) < (high[t] - open[t]);
   const bool volOk = HasValue(g_osc[t]) && g_osc[t] > (double)InpVolumeThresh;

   for(int i = FIRST_BREAK_LEVEL; i < LEVELS; i++)
   {
      if(!g_levels[i].show)
         continue;

      const bool up = CrossOver(t, close, g_levels[i].highUse);
      const bool down = CrossUnder(t, close, g_levels[i].lowUse);
      const int bit = 1 << i;

      if(up && bullWick)
         sig.bullWick = true;
      if(down && bearWick)
         sig.bearWick = true;
      if(up && !bullWick && volOk)
         sig.resBreak |= bit;
      if(down && !bearWick && volOk)
         sig.supBreak |= bit;
      if(up && volOk)
         sig.resAlert |= bit;
      if(down && volOk)
         sig.supAlert |= bit;
   }
}

//+------------------------------------------------------------------+
long SigKey(const BarSignal &sig)
{
   long key = sig.supBreak | (sig.resBreak << LEVELS);
   if(sig.bearWick)
      key |= 1 << (2 * LEVELS);
   if(sig.bullWick)
      key |= 1 << (2 * LEVELS + 1);
   return key;
}

//+------------------------------------------------------------------+
double LabelGap(const double barHigh, const double barLow)
{
   const double range = barHigh - barLow;
   double gap = range * 0.55;
   const double floorGap = 18.0 * _Point;
   if(gap < floorGap)
      gap = floorGap;
   return gap;
}

//+------------------------------------------------------------------+
// Panah menempel di high/low candle, label teks berada di luarnya.
double ArrowGap(const double barHigh, const double barLow)
{
   const double range = barHigh - barLow;
   double gap = range * 0.12;
   const double floorGap = 4.0 * _Point;
   if(gap < floorGap)
      gap = floorGap;
   return gap;
}

//+------------------------------------------------------------------+
void EnsureText(const string name, const datetime t, const double price,
                const string text, const color clr, const bool above)
{
   if(ObjectFind(0, name) < 0)
   {
      if(!ObjectCreate(0, name, OBJ_TEXT, 0, t, price))
         return;
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, false);
      ObjectSetString(0, name, OBJPROP_FONT, "Arial");
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   }

   ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, above ? ANCHOR_LOWER : ANCHOR_UPPER);
}

//+------------------------------------------------------------------+
void PaintBar(const int t, const datetime &time[],
              const double &high[], const double &low[],
              const BarSignal &sig, const bool deleteMissing)
{
   const string base = Prefix() + IntegerToString((long)time[t]);
   const double gap = LabelGap(high[t], low[t]);
   const double arrowGap = ArrowGap(high[t], low[t]);
   const bool bearish = sig.supBreak != 0 || sig.bearWick;
   const bool bullish = sig.resBreak != 0 || sig.bullWick;

   if(bearish)
      g_bearArr[t] = high[t] + arrowGap;
   else if(deleteMissing)
      g_bearArr[t] = EMPTY_VALUE;

   if(bullish)
      g_bullArr[t] = low[t] - arrowGap;
   else if(deleteMissing)
      g_bullArr[t] = EMPTY_VALUE;

   if(sig.supBreak != 0)
      EnsureText(base + "_SP", time[t], high[t] + gap,
                 "B " + MaskTags(sig.supBreak), clrRed, true);
   else if(deleteMissing)
      ObjectDelete(0, base + "_SP");

   if(sig.resBreak != 0)
      EnsureText(base + "_RS", time[t], low[t] - gap,
                 "B " + MaskTags(sig.resBreak), clrLimeGreen, false);
   else if(deleteMissing)
      ObjectDelete(0, base + "_RS");

   if(sig.bearWick)
      EnsureText(base + "_BR", time[t], high[t] + gap, "Bear Wick", clrRed, true);
   else if(deleteMissing)
      ObjectDelete(0, base + "_BR");

   if(sig.bullWick)
      EnsureText(base + "_BW", time[t], low[t] - gap, "Bull Wick", clrLimeGreen, false);
   else if(deleteMissing)
      ObjectDelete(0, base + "_BW");
}

//+------------------------------------------------------------------+
int OldestLabelShift(const int rates)
{
   const int maxShift = rates - 2;
   if(maxShift < 0)
      return -1;
   if(InpLabelBars <= 0)
      return maxShift;
   return MathMin(maxShift, InpLabelBars - 1);
}

//+------------------------------------------------------------------+
void RebuildLabels(const int rates, const datetime &time[],
                   const double &open[], const double &high[],
                   const double &low[], const double &close[])
{
   ObjectsDeleteAll(0, Prefix());
   g_liveSig = 0;
   if(!InpShowBreaks)
      return;

   const int oldest = OldestLabelShift(rates);
   for(int t = oldest; t >= 0; t--)
   {
      BarSignal sig;
      EvalBar(t, open, high, low, close, sig);
      if(t == 0)
         g_liveSig = SigKey(sig);
      if(SigKey(sig) == 0)
         continue;
      PaintBar(t, time, high, low, sig, false);
   }
}

//+------------------------------------------------------------------+
void RefreshLiveLabel(const datetime &time[],
                      const double &open[], const double &high[],
                      const double &low[], const double &close[])
{
   BarSignal sig;
   EvalBar(0, open, high, low, close, sig);
   const long key = SigKey(sig);
   if(key == 0 && g_liveSig == 0)
      return;

   PaintBar(0, time, high, low, sig, true);
   g_liveSig = key;
   ChartRedraw(0);
}

//+------------------------------------------------------------------+
void EmitAlerts(const BarSignal &sig)
{
   if(!InpAlerts)
      return;

   string tf = EnumToString(_Period);
   StringReplace(tf, "PERIOD_", "");

   for(int i = 0; i < LEVELS; i++)
   {
      const int bit = 1 << i;
      if((sig.supAlert & bit) != 0)
         Alert(StringFormat("%s %s %s Support Broken", _Symbol, tf, g_levels[i].name));
      if((sig.resAlert & bit) != 0)
         Alert(StringFormat("%s %s %s Resistance Broken", _Symbol, tf, g_levels[i].name));
   }
}

//+------------------------------------------------------------------+
// Garis digambar dengan offset -(right + 1), sama seperti plot() Pine.
// Satu bar tempat pivot baru muncul dikosongkan supaya segmen terputus.
void PlotLevels(const int rates, const int shift,
                const double &highUse[], const double &lowUse[],
                double &resBuf[], double &supBuf[])
{
   ArrayInitialize(resBuf, EMPTY_VALUE);
   ArrayInitialize(supBuf, EMPTY_VALUE);

   for(int t = 0; t < rates - 1; t++)
   {
      const int plot = t + shift;
      if(plot >= rates)
         break;

      if(HasValue(highUse[t]) && HasValue(highUse[t + 1]) && highUse[t] == highUse[t + 1])
         resBuf[plot] = highUse[t];

      if(HasValue(lowUse[t]) && HasValue(lowUse[t + 1]) && lowUse[t] == lowUse[t + 1])
         supBuf[plot] = lowUse[t];
   }

   // Teruskan level terakhir sampai candle paling kanan.
   const int tail = MathMin(shift, rates);
   for(int p = 0; p < tail; p++)
   {
      if(HasValue(highUse[0]))
         resBuf[p] = highUse[0];
      if(HasValue(lowUse[0]))
         supBuf[p] = lowUse[0];
   }
}

//+------------------------------------------------------------------+
// Level yang disembunyikan tidak dihitung dan buffernya dikosongkan.
bool BuildLevel(const int i, const int rates,
                const double &high[], const double &low[],
                double &resBuf[], double &supBuf[])
{
   if(!g_levels[i].show)
   {
      ArrayInitialize(resBuf, EMPTY_VALUE);
      ArrayInitialize(supBuf, EMPTY_VALUE);
      return true;
   }

   if(!ResizeSeries(g_levels[i].highUse, rates) ||
      !ResizeSeries(g_levels[i].lowUse, rates))
      return false;

   const int bars = g_levels[i].bars;
   BuildHeldLevel(rates, bars, bars, high, true, g_levels[i].highUse);
   BuildHeldLevel(rates, bars, bars, low, false, g_levels[i].lowUse);
   PlotLevels(rates, bars + 1, g_levels[i].highUse, g_levels[i].lowUse, resBuf, supBuf);
   return true;
}

//+------------------------------------------------------------------+
void BindLine(const int index, double &buf[], const bool show)
{
   SetIndexBuffer(index, buf, INDICATOR_DATA);
   ArraySetAsSeries(buf, true);
   PlotIndexSetDouble(index, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   if(!show)
   {
      PlotIndexSetInteger(index, PLOT_DRAW_TYPE, DRAW_NONE);
      PlotIndexSetInteger(index, PLOT_SHOW_DATA, false);
   }
}

//+------------------------------------------------------------------+
int OnInit()
{
   SetupLevel(0, InpShowShort, InpShortBars, "S", "Short-Term");
   SetupLevel(1, InpShowMid, InpMidBars, "I", "Intermediate-Term");
   SetupLevel(2, InpShowLong, InpLongBars, "L", "Long-Term");

   BindLine(0, g_resShort, InpShowShort);
   BindLine(1, g_supShort, InpShowShort);
   BindLine(2, g_resMid, InpShowMid);
   BindLine(3, g_supMid, InpShowMid);
   BindLine(4, g_resLong, InpShowLong);
   BindLine(5, g_supLong, InpShowLong);

   SetIndexBuffer(6, g_bullArr, INDICATOR_DATA);
   SetIndexBuffer(7, g_bearArr, INDICATOR_DATA);
   ArraySetAsSeries(g_bullArr, true);
   ArraySetAsSeries(g_bearArr, true);
   PlotIndexSetDouble(6, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetDouble(7, PLOT_EMPTY_VALUE, EMPTY_VALUE);
   PlotIndexSetInteger(6, PLOT_ARROW, 241);
   PlotIndexSetInteger(7, PLOT_ARROW, 242);

   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   IndicatorSetString(INDICATOR_SHORTNAME,
                      StringFormat("SNR Breaks(%d,%d,%d,%d)",
                                   InpShortBars, InpMidBars, InpLongBars, InpVolumeThresh));

   g_lastBarTime = 0;
   g_builtBars = 0;
   g_liveSig = 0;
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, Prefix());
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
   ArraySetAsSeries(time, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(tick_volume, true);
   ArraySetAsSeries(g_resShort, true);
   ArraySetAsSeries(g_supShort, true);
   ArraySetAsSeries(g_resMid, true);
   ArraySetAsSeries(g_supMid, true);
   ArraySetAsSeries(g_resLong, true);
   ArraySetAsSeries(g_supLong, true);
   ArraySetAsSeries(g_bullArr, true);
   ArraySetAsSeries(g_bearArr, true);

   // Level yang butuh bar lebih banyak dari histori cukup kosong dulu.
   const int need = EMA_LONG + 2;
   if(rates_total < need)
      return(0);

   const bool newBar = (prev_calculated > 0 && g_lastBarTime > 0 && time[0] != g_lastBarTime);
   const bool rebuild = (prev_calculated == 0 || newBar || rates_total != g_builtBars);

   if(!rebuild)
   {
      if(InpShowBreaks)
      {
         UpdateOscAtZero(tick_volume);
         RefreshLiveLabel(time, open, high, low, close);
      }
      return(rates_total);
   }

   if(!ResizeSeries(g_osc, rates_total) ||
      !BuildLevel(0, rates_total, high, low, g_resShort, g_supShort) ||
      !BuildLevel(1, rates_total, high, low, g_resMid, g_supMid) ||
      !BuildLevel(2, rates_total, high, low, g_resLong, g_supLong))
      return(0);

   BuildOsc(rates_total, tick_volume);
   ArrayInitialize(g_bullArr, EMPTY_VALUE);
   ArrayInitialize(g_bearArr, EMPTY_VALUE);
   RebuildLabels(rates_total, time, open, high, low, close);

   if(newBar)
   {
      BarSignal closed;
      EvalBar(1, open, high, low, close, closed);
      EmitAlerts(closed);
   }

   g_lastBarTime = time[0];
   g_builtBars = rates_total;
   ChartRedraw(0);
   return(rates_total);
}
