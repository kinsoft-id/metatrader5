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

   ChartRedraw(0);
   return(rates_total);
}