#property indicator_chart_window
#property indicator_buffers 5
#property indicator_plots   1

#property indicator_label1  "Open;High;Low;Close"
#property indicator_type1   DRAW_COLOR_CANDLES
#property indicator_color1  clrLimeGreen,clrRed
#property indicator_style1  STYLE_SOLID
#property indicator_width1  1

input group "Base Candle Settings"
input double InpBodyPercent = 30.0;      
input color  InpBoxColor    = clrYellow; 
input int    InpOpacity     = 150;       
input color  InpBullColor   = clrLimeGreen; // Warna candle base bullish
input color  InpBearColor   = clrRed;       // Warna candle base bearish

input group "Imbalance & PRZ Settings"
input bool   InpShowImbalance = true;              // Tampilkan kotak imbalance
input bool   InpShowPRZ       = true;              // Tampilkan PRZ pada base ber-imbalance
input bool   InpShowBroken    = false;             // Tampilkan PRZ yang sudah ditembus
input bool   InpBreakByWick   = true;              // Wick menembus = PRZ gugur (false = harus close)
input int    InpLookback      = 500;               // Jumlah bar yang dipindai
input double InpMinGapPoints  = 0;                 // Ukuran imbalance minimum (point)
input color  InpImbBullColor  = clrPaleGreen;      // Warna imbalance bullish
input color  InpImbBearColor  = clrLightPink;      // Warna imbalance bearish
input color  InpPrzBullColor  = clrDodgerBlue;     // Warna PRZ demand
input color  InpPrzBearColor  = clrOrangeRed;      // Warna PRZ supply
input color  InpBrokenColor   = clrGray;           // Warna PRZ yang ditembus

double openBuf[];
double highBuf[];
double lowBuf[];
double closeBuf[];
double colorBuf[];

int OnInit() {
   SetIndexBuffer(0, openBuf, INDICATOR_DATA);
   SetIndexBuffer(1, highBuf, INDICATOR_DATA);
   SetIndexBuffer(2, lowBuf, INDICATOR_DATA);
   SetIndexBuffer(3, closeBuf, INDICATOR_DATA);
   SetIndexBuffer(4, colorBuf, INDICATOR_COLOR_INDEX);

   PlotIndexSetDouble(0, PLOT_EMPTY_VALUE, 0.0);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 0, InpBullColor);
   PlotIndexSetInteger(0, PLOT_LINE_COLOR, 1, InpBearColor);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason) {
   ObjectsDeleteAll(0, "BaseBox_");
   ObjectsDeleteAll(0, "BaseImb_");
   ObjectsDeleteAll(0, "BasePRZ_");
}

bool IsBaseCandle(const double o, const double h, const double l, const double c)
{
   double range = h - l;
   return(range > 0 && MathAbs(o - c) / range * 100.0 <= InpBodyPercent);
}

void DrawRect(const string name, datetime t1, double p1, datetime t2, double p2,
              color clr, bool fill, int width)
{
   ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FILL, fill);
   ObjectSetInteger(0, name, OBJPROP_BACK, fill);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
}

// Imbalance = Fair Value Gap 3 candle: base (e), leg-out (e+1), konfirmasi (e+2).
// Hanya candle yang sudah close yang dinilai.
void DrawImbalanceZones(const int rates_total, const datetime &time[],
                        const double &open[], const double &high[], const double &low[], const double &close[])
{
   ObjectsDeleteAll(0, "BaseImb_");
   ObjectsDeleteAll(0, "BasePRZ_");

   int lastClosed = rates_total - 2;
   int first = (int)MathMax(0, rates_total - InpLookback);

   for(int e = first; e + 2 <= lastClosed; e++)
   {
      // e harus candle base terakhir dalam kelompoknya
      if(!IsBaseCandle(open[e], high[e], low[e], close[e])) continue;
      if(IsBaseCandle(open[e+1], high[e+1], low[e+1], close[e+1])) continue;

      // Gabungkan base yang berurutan menjadi satu zona
      int s = e;
      double zHigh = high[e], zLow = low[e];
      while(s > 0 && IsBaseCandle(open[s-1], high[s-1], low[s-1], close[s-1]))
      {
         s--;
         zHigh = MathMax(zHigh, high[s]);
         zLow  = MathMin(zLow, low[s]);
      }

      // Leg-out harus close di luar zona base dan meninggalkan gap
      double minGap = InpMinGapPoints * _Point;
      bool bull = (close[e+1] > zHigh && low[e+2] - high[e] > minGap);
      bool bear = (close[e+1] < zLow  && low[e] - high[e+2] > minGap);
      if(!bull && !bear) continue;

      string id = (string)time[e];

      if(InpShowImbalance)
         DrawRect("BaseImb_" + id,
                  time[e], bull ? low[e+2] : low[e],
                  time[e+2], bull ? high[e] : high[e+2],
                  bull ? InpImbBullColor : InpImbBearColor, true, 1);

      if(!InpShowPRZ) continue;

      // PRZ gugur jika ada wick (atau close) menembus sisi jauhnya
      int broken = -1;
      for(int j = e + 2; j <= lastClosed && broken < 0; j++)
         if(bull ? (InpBreakByWick ? low[j]  : close[j]) < zLow
                 : (InpBreakByWick ? high[j] : close[j]) > zHigh) broken = j;

      if(broken >= 0 && !InpShowBroken) continue;

      datetime right = (broken >= 0) ? time[broken] : time[rates_total-1] + 5 * PeriodSeconds();
      color clr = (broken >= 0) ? InpBrokenColor : (bull ? InpPrzBullColor : InpPrzBearColor);

      DrawRect("BasePRZ_" + id, time[s], zHigh, right, zLow, clr, false, 2);

      string label = "BasePRZ_txt_" + id;
      ObjectCreate(0, label, OBJ_TEXT, 0, right, bull ? zLow : zHigh);
      ObjectSetString(0, label, OBJPROP_TEXT, bull ? "PRZ Demand" : "PRZ Supply");
      ObjectSetInteger(0, label, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, label, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, label, OBJPROP_ANCHOR, bull ? ANCHOR_RIGHT_UPPER : ANCHOR_RIGHT_LOWER);
      ObjectSetInteger(0, label, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, label, OBJPROP_HIDDEN, true);
   }
}

int OnCalculate(const int rates_total, const int prev_calculated, const datetime &time[],
                const double &open[], const double &high[], const double &low[], const double &close[],
                const long &tick_volume[], const long &volume[], const int &spread[]) 
{
   int limit = (prev_calculated > 0) ? prev_calculated - 1 : 0;

   for(int i = limit; i < rates_total - 1; i++) // rates_total - 1 agar bisa mengambil time[i+1]
   {
      double range = high[i] - low[i];
      double body  = MathAbs(open[i] - close[i]);
      double currentPercent = (range > 0) ? (body / range) * 100.0 : 0;

      string objName = "BaseBox_" + (string)time[i];

      bool isBase = (currentPercent <= InpBodyPercent && range > 0);

      // Bar non-base dikosongkan (0.0) sehingga candle asli chart yang tampil
      openBuf[i]  = isBase ? open[i]  : 0.0;
      highBuf[i]  = isBase ? high[i]  : 0.0;
      lowBuf[i]   = isBase ? low[i]   : 0.0;
      closeBuf[i] = isBase ? close[i] : 0.0;
      colorBuf[i] = (close[i] >= open[i]) ? 0 : 1;

      if(isBase)
      {
         // Gunakan time[i] sebagai titik kiri dan time[i+1] sebagai titik kanan
         // Jika bar terakhir, kita gunakan perkiraan waktu bar berikutnya
         datetime time_right = (i < rates_total - 1) ? time[i+1] : time[i] + PeriodSeconds();

         if(ObjectFind(0, objName) < 0)
         {
            // Membuat Box dengan koordinat: (Waktu Kiri, High) ke (Waktu Kanan, Low)
            ObjectCreate(0, objName, OBJ_RECTANGLE, 0, time[i], high[i], time_right, low[i]);
            
            ObjectSetInteger(0, objName, OBJPROP_COLOR, InpBoxColor);
            ObjectSetInteger(0, objName, OBJPROP_FILL, true);
            ObjectSetInteger(0, objName, OBJPROP_BACK, true); 
            ObjectSetInteger(0, objName, OBJPROP_SELECTABLE, false);
            ObjectSetInteger(0, objName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
            ObjectSetInteger(0, objName, OBJPROP_HIDDEN, true);
         }
         else 
         {
            // Update posisi jika sudah ada (antisipasi resize chart)
            ObjectSetInteger(0, objName, OBJPROP_TIME, 0, time[i]);
            ObjectSetDouble(0, objName, OBJPROP_PRICE, 0, high[i]);
            ObjectSetInteger(0, objName, OBJPROP_TIME, 1, time_right);
            ObjectSetDouble(0, objName, OBJPROP_PRICE, 1, low[i]);
         }
      }
      else
      {
         ObjectDelete(0, objName);
      }
   }
   // Bar berjalan belum dinilai
   int last = rates_total - 1;
   if(last >= 0)
      openBuf[last] = highBuf[last] = lowBuf[last] = closeBuf[last] = 0.0;

   // Zona hanya berubah saat ada bar baru (atau histori dimuat ulang)
   if(prev_calculated != rates_total)
      DrawImbalanceZones(rates_total, time, open, high, low, close);

   ChartRedraw(0);
   return(rates_total);
}