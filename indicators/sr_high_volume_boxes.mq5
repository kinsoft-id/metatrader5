//+------------------------------------------------------------------+
//| sr_high_volume_boxes.mq5                                         |
//| Support and Resistance (High Volume Boxes) [ChartPrime]          |
//| Konversi dari Pine Script v5 © ChartPrime                        |
//| Mozilla Public License 2.0 - https://mozilla.org/MPL/2.0/        |
//+------------------------------------------------------------------+
#property copyright "ChartPrime — MPL 2.0"
#property link      "https://mozilla.org/MPL/2.0/"
#property version   "1.00"
#property description "Support and Resistance (High Volume Boxes) [ChartPrime]."
#property description "Box S/R berbasis pivot close + delta volume, break & retest (hold) marker."
#property indicator_chart_window
#property indicator_buffers 4
#property indicator_plots   4

#property indicator_label1  "Resistance Holds"
#property indicator_type1   DRAW_ARROW
#property indicator_color1  C'233,41,41'
#property indicator_width1  1

#property indicator_label2  "Support Holds"
#property indicator_type2   DRAW_ARROW
#property indicator_color2  C'32,202,38'
#property indicator_width2  1

#property indicator_label3  "Resistance as Support Holds"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  C'32,202,38'
#property indicator_width3  1

#property indicator_label4  "Support as Resistance Holds"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  C'233,41,41'
#property indicator_width4  1

input group "Settings"
input int    InpLookback    = 20;    // Lookback Period
input int    InpVolLen      = 2;     // Delta Volume Filter Length (lebih besar = filter box volume rendah)
input double InpBoxWidth    = 1.0;   // Adjust Box Width (x ATR 200)
input bool   InpRealVolume  = false; // Pakai real volume (false = tick volume)
input int    InpMaxBoxes    = 50;    // Maksimum jumlah box

input group "Tampilan"
input bool   InpShowVolText = true;  // Tampilkan teks "Vol: x"
input bool   InpShowLabels  = true;  // Tampilkan label Break Sup / Break Res
input color  InpSupColor    = C'76,175,80';   // Warna support (green)
input color  InpResColor    = C'255,82,82';   // Warna resistance (red)
input color  InpTextColor   = clrSilver;      // Warna teks box
input color  InpBreakSupLbl = C'200,70,70';   // Warna label Break Sup
input color  InpBreakResLbl = C'60,170,64';   // Warna label Break Res

#define ATR_LEN   200
#define VOL_HL    25
#define ARROW_CODE 116   // Wingdings diamond

struct SRBox
  {
   int       id;
   datetime  t1, t2;
   double    top, bot, vol;
   color     bgBase;
   double    alpha;
   color     border;
   ENUM_LINE_STYLE style;
  };

double g_bufResHolds[], g_bufSupHolds[], g_bufResAsSup[], g_bufSupAsRes[];

string  g_pfx = "SRHVB_";
SRBox   g_boxes[];
int     g_nextId = 0;
int     g_supId = -1, g_resId = -1;
double  g_supAlpha = 0.0, g_resAlpha = 0.0;

double  g_vol[];
int     g_done = -1;
bool    g_buy = true;
double  g_trSum = 0.0, g_atr = EMPTY_VALUE;
double  g_S = EMPTY_VALUE, g_S1 = EMPTY_VALUE, g_R = EMPTY_VALUE, g_R1 = EMPTY_VALUE;
bool    g_resIsSup = false, g_supIsRes = false;
int     g_lblCount = 0;

//+------------------------------------------------------------------+
bool Valid(const double v) { return v != EMPTY_VALUE; }

//+------------------------------------------------------------------+
void ResetState()
  {
   ObjectsDeleteAll(0, g_pfx);
   ArrayResize(g_boxes, 0);
   g_nextId = 0;
   g_supId = g_resId = -1;
   g_supAlpha = g_resAlpha = 0.0;
   g_done = -1;
   g_buy = true;
   g_trSum = 0.0;
   g_atr = EMPTY_VALUE;
   g_S = g_S1 = g_R = g_R1 = EMPTY_VALUE;
   g_resIsSup = g_supIsRes = false;
   g_lblCount = 0;
   ArrayInitialize(g_bufResHolds, EMPTY_VALUE);
   ArrayInitialize(g_bufSupHolds, EMPTY_VALUE);
   ArrayInitialize(g_bufResAsSup, EMPTY_VALUE);
   ArrayInitialize(g_bufSupAsRes, EMPTY_VALUE);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0, g_bufResHolds, INDICATOR_DATA);
   SetIndexBuffer(1, g_bufSupHolds, INDICATOR_DATA);
   SetIndexBuffer(2, g_bufResAsSup, INDICATOR_DATA);
   SetIndexBuffer(3, g_bufSupAsRes, INDICATOR_DATA);
   for(int p = 0; p < 4; p++)
     {
      PlotIndexSetInteger(p, PLOT_ARROW, ARROW_CODE);
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);
     }
   // atas bar: shift negatif (naik); bawah bar: shift positif (turun)
   PlotIndexSetInteger(0, PLOT_ARROW_SHIFT, -8);
   PlotIndexSetInteger(1, PLOT_ARROW_SHIFT,  8);
   PlotIndexSetInteger(2, PLOT_ARROW_SHIFT,  8);
   PlotIndexSetInteger(3, PLOT_ARROW_SHIFT, -8);
   IndicatorSetString(INDICATOR_SHORTNAME, "SR High Volume Boxes");
   g_pfx = StringFormat("SRHVB_%I64d_", ChartID());
   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, g_pfx);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
color Blend(const color c, const double alpha)
  {
   color bg = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   int r1 = bg & 0xFF, g1 = (bg >> 8) & 0xFF, b1 = (bg >> 16) & 0xFF;
   int r2 = c & 0xFF,  g2 = (c >> 8) & 0xFF,  b2 = (c >> 16) & 0xFF;
   int r = (int)(r1 + (r2 - r1) * alpha);
   int g = (int)(g1 + (g2 - g1) * alpha);
   int b = (int)(b1 + (b2 - b1) * alpha);
   return (color)(r | (g << 8) | (b << 16));
  }

//+------------------------------------------------------------------+
int FindBox(const int id)
  {
   if(id < 0)
      return -1;
   for(int k = ArraySize(g_boxes) - 1; k >= 0; k--)
      if(g_boxes[k].id == id)
         return k;
   return -1;
  }

void DeleteBoxObjects(const int id)
  {
   ObjectDelete(0, g_pfx + "F" + (string)id);
   ObjectDelete(0, g_pfx + "B" + (string)id);
   ObjectDelete(0, g_pfx + "T" + (string)id);
  }

int AddBox(datetime t1, datetime t2, double top, double bot, double vol,
           color bgBase, double alpha, color border)
  {
   int n = ArraySize(g_boxes);
   if(n >= InpMaxBoxes && n > 0)
     {
      DeleteBoxObjects(g_boxes[0].id);
      for(int k = 1; k < n; k++)
         g_boxes[k - 1] = g_boxes[k];
      n--;
     }
   ArrayResize(g_boxes, n + 1);
   g_boxes[n].id = g_nextId++;
   g_boxes[n].t1 = t1;
   g_boxes[n].t2 = t2;
   g_boxes[n].top = top;
   g_boxes[n].bot = bot;
   g_boxes[n].vol = vol;
   g_boxes[n].bgBase = bgBase;
   g_boxes[n].alpha = alpha;
   g_boxes[n].border = border;
   g_boxes[n].style = STYLE_SOLID;
   return g_boxes[n].id;
  }

void StyleBox(const int id, color bgBase, double alpha, color border, ENUM_LINE_STYLE style)
  {
   int k = FindBox(id);
   if(k < 0)
      return;
   g_boxes[k].bgBase = bgBase;
   g_boxes[k].alpha = alpha;
   g_boxes[k].border = border;
   g_boxes[k].style = style;
  }

void ExtendBox(const int id, datetime t2)
  {
   int k = FindBox(id);
   if(k >= 0)
      g_boxes[k].t2 = t2;
  }

//+------------------------------------------------------------------+
void SetRect(const string name, datetime t1, datetime t2, double p1, double p2,
             color clr, bool fill, ENUM_LINE_STYLE style)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, fill);
     }
   ObjectSetInteger(0, name, OBJPROP_TIME, 0, t1);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 0, p1);
   ObjectSetInteger(0, name, OBJPROP_TIME, 1, t2);
   ObjectSetDouble(0, name, OBJPROP_PRICE, 1, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, fill);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 1);
  }

void RenderBoxes()
  {
   for(int k = 0; k < ArraySize(g_boxes); k++)
     {
      string id = (string)g_boxes[k].id;
      SetRect(g_pfx + "F" + id, g_boxes[k].t1, g_boxes[k].t2, g_boxes[k].top, g_boxes[k].bot,
              Blend(g_boxes[k].bgBase, g_boxes[k].alpha), true, STYLE_SOLID);
      SetRect(g_pfx + "B" + id, g_boxes[k].t1, g_boxes[k].t2, g_boxes[k].top, g_boxes[k].bot,
              g_boxes[k].border, false, g_boxes[k].style);

      if(InpShowVolText)
        {
         string tn = g_pfx + "T" + id;
         datetime tm = g_boxes[k].t1 + (datetime)((g_boxes[k].t2 - g_boxes[k].t1) / 2);
         double pm = (g_boxes[k].top + g_boxes[k].bot) / 2.0;
         if(ObjectFind(0, tn) < 0)
           {
            ObjectCreate(0, tn, OBJ_TEXT, 0, tm, pm);
            ObjectSetInteger(0, tn, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, tn, OBJPROP_HIDDEN, true);
            ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_CENTER);
            ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
            ObjectSetInteger(0, tn, OBJPROP_COLOR, InpTextColor);
            ObjectSetString(0, tn, OBJPROP_TEXT, "Vol: " + DoubleToString(g_boxes[k].vol, 2));
           }
         ObjectSetInteger(0, tn, OBJPROP_TIME, 0, tm);
         ObjectSetDouble(0, tn, OBJPROP_PRICE, 0, pm);
        }
     }
  }

//+------------------------------------------------------------------+
void AddLabel(datetime t, double price, string text, bool above, color clr)
  {
   string n = g_pfx + "L" + (string)(g_lblCount++);
   ObjectCreate(0, n, OBJ_TEXT, 0, t, price);
   ObjectSetString(0, n, OBJPROP_TEXT, text);
   ObjectSetInteger(0, n, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, above ? ANCHOR_LOWER : ANCHOR_UPPER);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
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
   int L = MathMax(1, InpLookback);
   int vlen = MathMax(1, InpVolLen);
   if(rates_total < 2 * L + 3)
      return 0;

   if(prev_calculated == 0 || g_done >= rates_total - 1)
     {
      ResetState();
      ArrayResize(g_vol, rates_total);
     }
   else if(ArraySize(g_vol) < rates_total)
      ArrayResize(g_vol, rates_total + 64);

   int last = rates_total - 2;      // hanya bar yang sudah close
   if(last <= g_done)
      return rates_total;

   int per = PeriodSeconds();
   bool changed = false;

   for(int i = g_done + 1; i <= last; i++)
     {
      //--- delta volume
      double v = InpRealVolume ? (double)volume[i] : (double)tick_volume[i];
      if(close[i] > open[i])
         g_buy = true;
      else if(close[i] < open[i])
         g_buy = false;
      double vol = g_buy ? v : -v;
      g_vol[i] = vol;

      //--- ATR (RMA 200)
      double tr = (i == 0) ? high[i] - low[i]
                  : MathMax(high[i] - low[i], MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
      if(i < ATR_LEN)
        {
         g_trSum += tr;
         if(i == ATR_LEN - 1)
            g_atr = g_trSum / ATR_LEN;
        }
      else
         g_atr = (g_atr * (ATR_LEN - 1) + tr) / ATR_LEN;

      //--- vol_hi / vol_lo (Vol/2.5 selama vol_len bar)
      bool volOk = (i >= vlen - 1);
      double vhi = -DBL_MAX, vlo = DBL_MAX;
      if(volOk)
         for(int k = 0; k < vlen; k++)
           {
            double x = g_vol[i - k] / 2.5;
            vhi = MathMax(vhi, x);
            vlo = MathMin(vlo, x);
           }

      //--- highest/lowest Vol 25 bar
      double hi25 = -DBL_MAX, lo25 = DBL_MAX;
      for(int k = 0; k < VOL_HL && i - k >= 0; k++)
        {
         hi25 = MathMax(hi25, g_vol[i - k]);
         lo25 = MathMin(lo25, g_vol[i - k]);
        }

      //--- simpan nilai bar sebelumnya
      double pS = g_S, pS1 = g_S1, pR = g_R, pR1 = g_R1;

      //--- pivot (src = close)
      bool pivHigh = false, pivLow = false;
      int c = i - L;
      if(c >= L)
        {
         pivHigh = true;
         pivLow = true;
         for(int k = c - L; k <= c + L; k++)
           {
            if(k == c)
               continue;
            if(close[k] > close[c])
               pivHigh = false;
            if(close[k] < close[c])
               pivLow = false;
           }
        }

      double width = Valid(g_atr) ? g_atr * InpBoxWidth : EMPTY_VALUE;

      //--- support baru
      if(pivLow && volOk && Valid(width) && vol > vhi)
        {
         g_S = close[c];
         g_S1 = g_S - width;
         g_supAlpha = (hi25 > 0) ? MathMin(1.0, MathMax(0.0, vol / hi25)) * 0.7 : 0.0;
         g_supId = AddBox(time[c], time[i] + per, g_S, g_S1, vol, InpSupColor, g_supAlpha, InpSupColor);
        }
      //--- resistance baru
      if(pivHigh && volOk && Valid(width) && vol < vlo)
        {
         g_R = close[c];
         g_R1 = g_R + width;
         g_resAlpha = (lo25 < 0) ? MathMin(1.0, MathMax(0.0, vol / lo25)) * 0.7 : 0.0;
         g_resId = AddBox(time[c], time[i] + per, g_R1, g_R, vol, InpResColor, g_resAlpha, InpResColor);
        }

      //--- perpanjang box aktif
      ExtendBox(g_supId, time[i] + per);
      ExtendBox(g_resId, time[i] + per);

      //--- kondisi break / hold (ta.crossover / ta.crossunder)
      bool havePrev = (i >= 1);
      bool brRes = false, resHolds = false, supHolds = false, brSup = false;
      if(havePrev)
        {
         if(Valid(g_R1) && Valid(pR1))
            brRes = low[i] > g_R1 && low[i - 1] <= pR1;
         if(Valid(g_R) && Valid(pR))
            resHolds = high[i] < g_R && high[i - 1] >= pR;
         if(Valid(g_S) && Valid(pS))
            supHolds = low[i] > g_S && low[i - 1] <= pS;
         if(Valid(g_S1) && Valid(pS1))
            brSup = high[i] < g_S1 && high[i - 1] >= pS1;
        }

      //--- warna box
      if(brSup)
         StyleBox(g_supId, clrRed, 0.2, InpResColor, STYLE_DASH);
      if(supHolds)
         StyleBox(g_supId, InpSupColor, g_supAlpha, InpSupColor, STYLE_SOLID);
      if(brRes)
         StyleBox(g_resId, clrLime, 0.2, InpSupColor, STYLE_DASH);
      if(resHolds)
         StyleBox(g_resId, InpResColor, g_resAlpha, InpResColor, STYLE_SOLID);

      //--- marker (offset -1 => di bar sebelumnya) memakai state [1]
      if(havePrev)
        {
         if(resHolds)
            g_bufResHolds[i - 1] = high[i - 1];
         if(supHolds)
            g_bufSupHolds[i - 1] = low[i - 1];
         if(brRes && g_resIsSup)
            g_bufResAsSup[i - 1] = low[i - 1];
         if(brSup && g_supIsRes)
            g_bufSupAsRes[i - 1] = high[i - 1];

         if(InpShowLabels)
           {
            if(brSup && !g_supIsRes && Valid(pS))
               AddLabel(time[i - 1], pS, "Break Sup", true, InpBreakSupLbl);
            if(brRes && !g_resIsSup && Valid(pR))
               AddLabel(time[i - 1], pR, "Break Res", false, InpBreakResLbl);
           }
        }

      //--- update state res_is_sup / sup_is_res
      if(brRes)
         g_resIsSup = true;
      else if(resHolds)
         g_resIsSup = false;
      if(brSup)
         g_supIsRes = true;
      else if(supHolds)
         g_supIsRes = false;

      changed = true;
     }

   g_done = last;

   if(changed)
     {
      RenderBoxes();
      ChartRedraw();
     }
   return rates_total;
  }
//+------------------------------------------------------------------+
