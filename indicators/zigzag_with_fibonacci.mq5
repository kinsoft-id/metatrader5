//+------------------------------------------------------------------+
//|                                    zigzag_with_fibonacci.mq5     |
//|  Port of "ZigZag with Fibonacci Levels" (Pine v4, LonesomeTheBlue)|
//+------------------------------------------------------------------+
#property copyright "Port of LonesomeTheBlue ZigZag with Fibonacci Levels"
#property version   "1.00"
#property indicator_chart_window
#property indicator_buffers 0
#property indicator_plots   0

enum ENUM_LABEL_LOC { LABEL_LEFT = 0, LABEL_RIGHT = 1 };

input int            InpPeriod      = 15;            // ZigZag Period
input bool           InpShowZigzag  = true;          // Show Zig Zag
input bool           InpShowFibo    = true;          // Show Fibonacci Ratios
input color          InpLabelColor  = clrDodgerBlue; // Text Color for Fibo Levels
input color          InpFiboColor   = clrDodgerBlue;      // Line Color for Fibo Levels
input color          InpUpColor     = clrDodgerBlue;      // Zigzag Up Color
input color          InpDownColor   = clrRed;        // Zigzag Down Color
input ENUM_LABEL_LOC InpLabelLoc    = LABEL_LEFT;    // Label Location
input bool           InpEn236       = true;          // Enable Level 0.236
input bool           InpEn382       = true;          // Enable Level 0.382
input bool           InpEn500       = true;          // Enable Level 0.500
input bool           InpEn618       = true;          // Enable Level 0.618
input bool           InpEn786       = true;          // Enable Level 0.786
input int            InpMaxBars     = 3000;          // Max bars to analyze
input int            InpMaxSegments = 300;           // Max zigzag segments drawn

#define PFX_ZZ  "ZZF_zz_"
#define PFX_FIB "ZZF_fib_"

double g_ratios[];
int    g_shown = 1;

// pivot list (chronological, last = newest)
double g_pv[];     // price
int    g_pb[];     // bar index
int    g_pd[];     // direction of the leg that ends at this pivot
int    g_cnt = 0;

string g_sig = "";

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpPeriod < 2)
      return INIT_PARAMETERS_INCORRECT;

   ArrayResize(g_ratios, 0);
   g_shown = 1;
   Push(g_ratios, 0.0);
   if(InpEn236) { Push(g_ratios, 0.236); g_shown++; }
   if(InpEn382) { Push(g_ratios, 0.382); g_shown++; }
   if(InpEn500) { Push(g_ratios, 0.500); g_shown++; }
   if(InpEn618) { Push(g_ratios, 0.618); g_shown++; }
   if(InpEn786) { Push(g_ratios, 0.786); g_shown++; }
   for(int x = 1; x <= 5; x++)
   {
      Push(g_ratios, x);
      Push(g_ratios, x + 0.272);
      Push(g_ratios, x + 0.414);
      Push(g_ratios, x + 0.618);
   }
   IndicatorSetString(INDICATOR_SHORTNAME, "ZigZag Fibo(" + IntegerToString(InpPeriod) + ")");
   g_sig = "";
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PFX_ZZ);
   ObjectsDeleteAll(0, PFX_FIB);
}

void Push(double &arr[], double v)
{
   int n = ArraySize(arr);
   ArrayResize(arr, n + 1);
   arr[n] = v;
}

//+------------------------------------------------------------------+
string FmtRatio(double r)
{
   string s = DoubleToString(r, 3);
   while(StringLen(s) > 0 && StringGetCharacter(s, StringLen(s) - 1) == '0')
      s = StringSubstr(s, 0, StringLen(s) - 1);
   if(StringLen(s) > 0 && StringGetCharacter(s, StringLen(s) - 1) == '.')
      s = StringSubstr(s, 0, StringLen(s) - 1);
   return s;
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
   if(rates_total < InpPeriod + 2)
      return 0;

   int start = MathMax(InpPeriod - 1, rates_total - InpMaxBars);

   // ---- build zigzag pivots chronologically
   g_cnt = 0;
   ArrayResize(g_pv, 0);
   ArrayResize(g_pb, 0);
   ArrayResize(g_pd, 0);

   int dir = 0;
   for(int i = start; i < rates_total; i++)
   {
      bool ph = true, pl = true;
      for(int k = i - InpPeriod + 1; k < i; k++)
      {
         if(high[k] > high[i]) ph = false;
         if(low[k]  < low[i])  pl = false;
         if(!ph && !pl) break;
      }

      int prevDir = dir;
      if(ph && !pl)      dir = 1;
      else if(pl && !ph) dir = -1;

      if(!(ph || pl))
         continue;

      double val = (dir == 1) ? (ph ? high[i] : EMPTY_VALUE)
                              : (pl ? low[i]  : EMPTY_VALUE);

      if(dir != prevDir)
      {
         if(val == EMPTY_VALUE) continue;
         ArrayResize(g_pv, g_cnt + 1);
         ArrayResize(g_pb, g_cnt + 1);
         ArrayResize(g_pd, g_cnt + 1);
         g_pv[g_cnt] = val;
         g_pb[g_cnt] = i;
         g_pd[g_cnt] = dir;
         g_cnt++;
      }
      else if(val != EMPTY_VALUE)
      {
         if(g_cnt == 0)
         {
            ArrayResize(g_pv, 1);
            ArrayResize(g_pb, 1);
            ArrayResize(g_pd, 1);
            g_pv[0] = val; g_pb[0] = i; g_pd[0] = dir; g_cnt = 1;
         }
         else if((dir == 1 && val > g_pv[g_cnt - 1]) || (dir == -1 && val < g_pv[g_cnt - 1]))
         {
            g_pv[g_cnt - 1] = val;
            g_pb[g_cnt - 1] = i;
         }
      }
   }

   // ---- redraw only when something changed
   string sig = IntegerToString(rates_total) + "|" + IntegerToString(g_cnt);
   if(g_cnt > 0)
      sig += "|" + DoubleToString(g_pv[g_cnt - 1], _Digits) + "|" + IntegerToString(g_pb[g_cnt - 1]);
   if(g_cnt > 1)
      sig += "|" + DoubleToString(g_pv[g_cnt - 2], _Digits) + "|" + IntegerToString(g_pb[g_cnt - 2]);
   if(sig == g_sig)
      return rates_total;
   g_sig = sig;

   DrawZigzag(time);
   DrawFibo(time, rates_total);
   ChartRedraw();
   return rates_total;
}

//+------------------------------------------------------------------+
void DrawZigzag(const datetime &time[])
{
   ObjectsDeleteAll(0, PFX_ZZ);
   if(!InpShowZigzag || g_cnt < 2)
      return;

   int first = MathMax(1, g_cnt - InpMaxSegments);
   for(int j = first; j < g_cnt; j++)
   {
      string name = PFX_ZZ + IntegerToString(j);
      ObjectCreate(0, name, OBJ_TREND, 0, time[g_pb[j - 1]], g_pv[j - 1], time[g_pb[j]], g_pv[j]);
      ObjectSetInteger(0, name, OBJPROP_COLOR, g_pd[j] == 1 ? InpUpColor : InpDownColor);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   }
}

//+------------------------------------------------------------------+
void DrawFibo(const datetime &time[], const int rates_total)
{
   ObjectsDeleteAll(0, PFX_FIB);
   if(!InpShowFibo || g_cnt < 3)
      return;

   // Pine: zigzag[2]=prev pivot (p1), zigzag[4]=pivot before it (p2), zigzag[0]=latest
   double latest = g_pv[g_cnt - 1];
   double p1     = g_pv[g_cnt - 2];
   double p2     = g_pv[g_cnt - 3];
   int    b2     = g_pb[g_cnt - 3];
   int    dir    = g_pd[g_cnt - 1];
   double diff   = p2 - p1;

   datetime tStart = time[b2];
   int      psec   = PeriodSeconds();
   datetime tLabel = (InpLabelLoc == LABEL_LEFT) ? tStart - psec : time[rates_total - 1] + 15 * psec;

   bool stopit = false;
   int n = ArraySize(g_ratios);
   for(int x = 0; x < n; x++)
   {
      if(stopit && x > g_shown)
         break;

      double price = p1 + diff * g_ratios[x];

      string ln = PFX_FIB + "ln_" + IntegerToString(x);
      ObjectCreate(0, ln, OBJ_TREND, 0, tStart, price, time[rates_total - 1], price);
      ObjectSetInteger(0, ln, OBJPROP_COLOR, InpFiboColor);
      ObjectSetInteger(0, ln, OBJPROP_WIDTH, 1);
      ObjectSetInteger(0, ln, OBJPROP_RAY_RIGHT, true);
      ObjectSetInteger(0, ln, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, ln, OBJPROP_HIDDEN, true);

      string lb = PFX_FIB + "lb_" + IntegerToString(x);
      ObjectCreate(0, lb, OBJ_TEXT, 0, tLabel, price);
      ObjectSetString(0, lb, OBJPROP_TEXT, FmtRatio(g_ratios[x]) + "(" + DoubleToString(price, _Digits) + ")");
      ObjectSetInteger(0, lb, OBJPROP_COLOR, InpLabelColor);
      ObjectSetInteger(0, lb, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, lb, OBJPROP_ANCHOR, InpLabelLoc == LABEL_LEFT ? ANCHOR_RIGHT : ANCHOR_LEFT);
      ObjectSetInteger(0, lb, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, lb, OBJPROP_HIDDEN, true);

      if((dir == 1 && price > latest) || (dir == -1 && price < latest))
         stopit = true;
   }
}
//+------------------------------------------------------------------+
