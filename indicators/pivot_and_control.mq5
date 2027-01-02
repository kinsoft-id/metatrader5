//+------------------------------------------------------------------+
//|                                            Pivot_And_Control.mq5 |
//|                                  Copyright 2026, User            |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, User"
#property description "Zona RBR & DBD, titik pivot, dan garis Floor/Ceiling otomatis"
#property strict
#property indicator_chart_window
#property indicator_plots 0

input group "--- ZONA RBR / DBD ---"
input double InpBasingRatio    = 0.50; // Rasio maksimal body candle untuk Base
input double InpImpulsiveRatio = 0.55; // Rasio minimal body candle untuk Leg In/Out
input int    InpMaxBase        = 6;    // Maksimal candle base berurutan
input int    InpZoneScanBars   = 2000; // Jumlah candle untuk mencari zona
input bool   InpShowZones      = true; // Tampilkan kotak zona
input int    InpMaxZones       = 5;    // Maksimal kotak per jenis (RBR / DBD)
input color  InpRbrColor       = clrSkyBlue;     // Warna zona RBR
input color  InpDbdColor       = clrLightSalmon; // Warna zona DBD

input group "--- PENANDA PIVOT ---"
input bool  InpShowPivot     = true;    // Tampilkan bullet pivot
input int   InpPivotLeftBars = 5;       // Titik terendah/tertinggi dibanding N candle sebelumnya
input int   InpPivotScanBars = 500;     // Jumlah candle yang diperiksa
input int   InpPivotSize     = 1;       // Ukuran bullet pivot (1 - 5)
input color InpPivotBuyColor  = clrBlue; // Warna pivot buy
input color InpPivotSellColor = clrRed;  // Warna pivot sell

input group "--- FLOOR / CEILING ---"
input double InpAreaPercent = 25.0;  // Lebar garis bantu area lantai/atap (% dari range)
input int    InpMinPivots   = 1;     // Minimal titik pivot di dalam zona
input color  InpFloorColor   = clrBlue; // Warna garis Floor
input color  InpCeilingColor = clrRed;  // Warna garis Ceiling
input color  InpMidColor     = clrDarkGreen; // Warna garis tengah
input double InpCutLossPercent = 30.0;  // Jarak CutLoss di luar Floor/Ceiling (% dari lebar area)

#define PREF      "PNCI_"
#define ZONE_PREF "PNCI_Z_"
#define PIV_PREF  "PNCI_P_"
#define LINE_PREF "PNCI_L_"

struct Zone
{
   datetime time;      // candle Leg Out
   datetime since;     // candle Leg In, awal zona terbentuk
   double   high;      // batas atas base
   double   low;       // batas bawah base
   int      mitPct;    // persentase mitigasi
};

datetime g_barTime = 0;
// Zona pilihan user (klik label zona), 0 = otomatis
datetime g_pickFloor = 0;
datetime g_pickCeiling = 0;

//+------------------------------------------------------------------+
//| Candle                                                           |
//+------------------------------------------------------------------+
bool IsImpulsive(const MqlRates &r)
{
   double range = r.high - r.low;
   if(range <= 0.0) return false;
   return (MathAbs(r.close - r.open) > range * InpImpulsiveRatio);
}

bool IsBasing(const MqlRates &r)
{
   double range = r.high - r.low;
   if(range <= 0.0) return false;
   double body = MathAbs(r.close - r.open);
   return (body <= range * InpImpulsiveRatio && body <= range * InpBasingRatio);
}

//+------------------------------------------------------------------+
//| Zona RBR (demand) dan DBD (supply) yang belum jebol              |
//+------------------------------------------------------------------+
void AddZone(Zone &list[], const Zone &zone)
{
   int n = ArraySize(list);
   ArrayResize(list, n + 1, 32);
   list[n] = zone;
}

// Hasil diurutkan dari yang terbaru
void ScanZones(const MqlRates &rates[], const int total, Zone &rbr[], Zone &dbd[])
{
   int limit = MathMin(InpZoneScanBars, total - InpMaxBase - 2);
   for(int i = 1; i < limit; i++)
   {
      if(!IsImpulsive(rates[i])) continue;

      int baseCount = 0;
      double baseHigh = -DBL_MAX, baseLow = DBL_MAX;
      for(int j = i + 1; j <= i + InpMaxBase && IsBasing(rates[j]); j++)
      {
         baseCount++;
         baseHigh = MathMax(baseHigh, rates[j].high);
         baseLow  = MathMin(baseLow, rates[j].low);
      }
      if(baseCount < 1 || baseHigh <= baseLow) continue;

      int legIn = i + 1 + baseCount;
      if(!IsImpulsive(rates[legIn])) continue;

      bool legInUp  = (rates[legIn].close > rates[legIn].open);
      bool legOutUp = (rates[i].close > rates[i].open);
      if(legInUp != legOutUp) continue; // hanya RBR dan DBD

      // RBR: Close Leg Out di atas base | DBD: Close Leg Out di bawah base
      if(legOutUp  && rates[i].close <= baseHigh) continue;
      if(!legOutUp && rates[i].close >= baseLow) continue;

      double deepest = 0.0;
      bool broken = false;
      for(int k = i - 1; k >= 1 && !broken; k--)
      {
         if(legOutUp)
         {
            if(rates[k].low < baseLow) broken = true;
            else if(rates[k].low <= baseHigh) deepest = MathMax(deepest, baseHigh - rates[k].low);
         }
         else
         {
            if(rates[k].high > baseHigh) broken = true;
            else if(rates[k].high >= baseLow) deepest = MathMax(deepest, rates[k].high - baseLow);
         }
      }
      if(broken) continue;

      Zone zone;
      zone.time   = rates[i].time;
      zone.since  = rates[legIn].time;
      zone.high   = baseHigh;
      zone.low    = baseLow;
      zone.mitPct = (int)MathMin(100.0, MathRound(deepest / (baseHigh - baseLow) * 100.0));
      if(legOutUp) AddZone(rbr, zone);
      else         AddZone(dbd, zone);
   }
}

int FindZone(const Zone &zones[], const datetime time)
{
   for(int i = ArraySize(zones) - 1; i >= 0; i--)
      if(zones[i].time == time) return i;
   return -1;
}

void DrawZones(const Zone &zones[], const string type, const color clr, const color txtClr, const datetime picked)
{
   datetime endTime = g_barTime + PeriodSeconds(_Period) * 8;
   for(int i = 0; i < ArraySize(zones); i++)
   {
      bool isPicked = (zones[i].time == picked);
      if(i >= InpMaxZones && !isPicked) continue; // zona pilihan tetap digambar
      string id = type + "_" + IntegerToString((long)zones[i].time);
      string name = ZONE_PREF + id;
      if(!ObjectCreate(0, name, OBJ_RECTANGLE, 0, zones[i].time, zones[i].low, endTime, zones[i].high)) continue;
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);

      string label = (zones[i].mitPct > 0 ? IntegerToString(zones[i].mitPct) + "% " : "Fresh ") + type;
      string textName = ZONE_PREF + "T_" + id;
      DrawText(textName, endTime, (zones[i].high + zones[i].low) / 2.0, isPicked ? "[x] " + label : label,
               zones[i].mitPct > 0 ? clrSlateGray : txtClr, ANCHOR_LEFT);
      // Label zona bisa diklik
      ObjectSetInteger(0, textName, OBJPROP_SELECTABLE, true);
      ObjectSetInteger(0, textName, OBJPROP_ZORDER, 10);
      ObjectSetString(0, textName, OBJPROP_TOOLTIP, isPicked ? "Klik: kembali otomatis"
                      : (type == "RBR" ? "Klik: jadikan lantai" : "Klik: jadikan atap"));
   }
}

//+------------------------------------------------------------------+
//| Pivot                                                            |
//+------------------------------------------------------------------+
// Pivot buy: low terendah dibanding N candle sebelumnya, lalu ada 2 candle bullish (tidak harus
// berurutan) di atas low tersebut sebelum low-nya ditembus. Pivot sell kebalikannya.
bool IsPivot(const MqlRates &rates[], const int i, const bool isBuy)
{
   double level = isBuy ? rates[i].low : rates[i].high;

   for(int k = 1; k <= InpPivotLeftBars; k++)
      if(isBuy ? rates[i+k].low <= level : rates[i+k].high >= level) return false;

   // Hanya candle yang sudah close, supaya bullet tidak hilang-muncul
   int count = 0;
   for(int j = i - 1; j >= 1; j--)
   {
      if(isBuy ? rates[j].low < level : rates[j].high > level) return false;
      bool confirm = isBuy ? (rates[j].close > rates[j].open && rates[j].low > level)
                           : (rates[j].close < rates[j].open && rates[j].high < level);
      if(confirm && ++count == 2) return true;
   }
   return false;
}

void DrawPivotBullet(const bool isBuy, const datetime time, const double price)
{
   string name = PIV_PREF + (isBuy ? "B_" : "S_") + IntegerToString((long)time);
   if(!ObjectCreate(0, name, OBJ_ARROW, 0, time, price)) return;
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, 159); // bullet Wingdings
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, isBuy ? ANCHOR_TOP : ANCHOR_BOTTOM);
   ObjectSetInteger(0, name, OBJPROP_COLOR, isBuy ? InpPivotBuyColor : InpPivotSellColor);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, InpPivotSize);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, (isBuy ? "Pivot Buy @ " : "Pivot Sell @ ") + DoubleToString(price, _Digits));
}

struct Pivot
{
   datetime time;
   double   price;
};

void AddPivot(Pivot &list[], const datetime time, const double price)
{
   int n = ArraySize(list);
   ArrayResize(list, n + 1, 64);
   list[n].time  = time;
   list[n].price = price;
}

void ScanPivots(const MqlRates &rates[], const int total, Pivot &pivotBuy[], Pivot &pivotSell[])
{
   int left = MathMax(InpPivotLeftBars, 0);
   int oldest = MathMin(InpPivotScanBars, total - 1 - left);
   for(int i = oldest; i >= 3; i--)
   {
      if(IsPivot(rates, i, true))
      {
         AddPivot(pivotBuy, rates[i].time, rates[i].low);
         if(InpShowPivot) DrawPivotBullet(true, rates[i].time, rates[i].low);
      }
      if(IsPivot(rates, i, false))
      {
         AddPivot(pivotSell, rates[i].time, rates[i].high);
         if(InpShowPivot) DrawPivotBullet(false, rates[i].time, rates[i].high);
      }
   }
}

//+------------------------------------------------------------------+
//| Floor / Ceiling                                                  |
//+------------------------------------------------------------------+
// Pivot di dalam kotak zona. Pivot yang terbentuk sebelum zonanya ada tidak dihitung
int CountInZone(const Pivot &pivots[], const Zone &zone)
{
   int count = 0;
   for(int i = ArraySize(pivots) - 1; i >= 0; i--)
      if(pivots[i].time >= zone.since && pivots[i].price >= zone.low && pivots[i].price <= zone.high) count++;
   return count;
}

// Pivot sejak zona terbentuk yang berada di antara harga dan zona, tanpa menyentuh zona
int CountBeforeZone(const Pivot &pivots[], const Zone &zone, const bool isFloor, const double price)
{
   int count = 0;
   for(int i = ArraySize(pivots) - 1; i >= 0; i--)
   {
      if(pivots[i].time < zone.since) continue;
      double level = pivots[i].price;
      if(isFloor ? (level > zone.high && level < price) : (level < zone.low && level > price)) count++;
   }
   return count;
}

// Lantai dan atap dinilai sendiri-sendiri.
// Lantai: RBR terdekat di bawah harga yang berisi pivot buy. Atap: DBD terdekat di atas harga yang
// berisi pivot sell. Jika tidak ada zona yang disentuh pivot: RBR terdekat di bawah pivot buy,
// atau DBD terdekat di atas pivot sell. Zona pilihan user (klik) dipakai tanpa syarat harga maupun pivot.
// Return -1 jika tidak ada
int FindSide(const Zone &zones[], const Pivot &pivots[], const bool isFloor, const double price,
             const datetime picked, int &pivotCount, bool &touched)
{
   touched = true;
   if(picked != 0)
   {
      int i = FindZone(zones, picked);
      if(i >= 0) pivotCount = CountInZone(pivots, zones[i]);
      return i;
   }

   // pass 0: pivot di dalam zona, pass 1: pivot di antara harga dan zona
   for(int pass = 0; pass < 2; pass++)
   {
      int best = -1;
      for(int i = 0; i < ArraySize(zones); i++)
      {
         // Garis memakai distal: batas bawah RBR, batas atas DBD
         if(isFloor ? zones[i].low >= price : zones[i].high <= price) continue;
         if(best >= 0 && (isFloor ? zones[i].low <= zones[best].low : zones[i].high >= zones[best].high)) continue;

         int count = (pass == 0) ? CountInZone(pivots, zones[i])
                                 : CountBeforeZone(pivots, zones[i], isFloor, price);
         if(count < InpMinPivots) continue;

         best = i;
         pivotCount = count;
      }
      if(best >= 0)
      {
         touched = (pass == 0);
         return best;
      }
   }
   return -1;
}

// Cadangan jika tidak ada zona: pivot buy terendah di bawah harga / pivot sell tertinggi di atas harga.
// Return 0 jika tidak ada
double ExtremePivot(const Pivot &pivots[], const bool isFloor, const double price)
{
   double best = 0.0;
   for(int i = ArraySize(pivots) - 1; i >= 0; i--)
   {
      double level = pivots[i].price;
      if(isFloor ? level >= price : level <= price) continue;
      if(best == 0.0 || (isFloor ? level < best : level > best)) best = level;
   }
   return best;
}

void DrawLevel(const string name, const double price, const color clr, const ENUM_LINE_STYLE style, const int width)
{
   if(!ObjectCreate(0, name, OBJ_HLINE, 0, 0, price)) return;
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void DrawText(const string name, const datetime time, const double price, const string text,
              const color clr, const ENUM_ANCHOR_POINT anchor)
{
   if(!ObjectCreate(0, name, OBJ_TEXT, 0, time, price)) return;
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial Bold");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void DrawStatus(const string text)
{
   string name = LINE_PREF + "Status";
   if(!ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0)) return;
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_LOWER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 10);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
   ObjectSetInteger(0, name, OBJPROP_COLOR, (color)ChartGetInteger(0, CHART_COLOR_FOREGROUND));
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

//+------------------------------------------------------------------+
//| Hitung ulang semua objek. false = history belum siap             |
//+------------------------------------------------------------------+
bool Rebuild()
{
   int need = MathMax(InpZoneScanBars + InpMaxBase + 2, InpPivotScanBars + InpPivotLeftBars + 1);
   MqlRates rates[];
   ArraySetAsSeries(rates, true);
   int total = CopyRates(_Symbol, _Period, 0, need, rates);
   if(total <= InpPivotLeftBars + InpMaxBase + 3) return false;

   ObjectsDeleteAll(0, PREF);

   Zone rbr[], dbd[];
   ScanZones(rates, total, rbr, dbd);
   // Zona pilihan yang sudah jebol kembali ke otomatis
   if(FindZone(rbr, g_pickFloor) < 0)   g_pickFloor = 0;
   if(FindZone(dbd, g_pickCeiling) < 0) g_pickCeiling = 0;
   if(InpShowZones)
   {
      DrawZones(rbr, "RBR", InpRbrColor, InpFloorColor, g_pickFloor);
      DrawZones(dbd, "DBD", InpDbdColor, InpCeilingColor, g_pickCeiling);
   }

   Pivot pivotBuy[], pivotSell[];
   ScanPivots(rates, total, pivotBuy, pivotSell);

   // Memakai close candle terakhir supaya garis tidak berubah di tengah candle
   int floorPivots = 0, ceilingPivots = 0;
   bool floorTouched = true, ceilingTouched = true;
   int f = FindSide(rbr, pivotBuy,  true,  rates[1].close, g_pickFloor,   floorPivots,   floorTouched);
   int c = FindSide(dbd, pivotSell, false, rates[1].close, g_pickCeiling, ceilingPivots, ceilingTouched);
   double floorPrice   = (f >= 0) ? rbr[f].low  : ExtremePivot(pivotBuy,  true,  rates[1].close);
   double ceilingPrice = (c >= 0) ? dbd[c].high : ExtremePivot(pivotSell, false, rates[1].close);

   if(floorPrice > 0.0)
   {
      DrawLevel(LINE_PREF + "Floor", floorPrice, InpFloorColor, STYLE_SOLID, 2);
      DrawText(LINE_PREF + "TxtFloor", g_barTime, floorPrice,
               f < 0 ? "Floor (pivot terendah)" : "Floor (" + IntegerToString(floorPivots) + (g_pickFloor != 0 ? " pivot, manual)" : (floorTouched ? " pivot)" : " pivot di atasnya)")),
               InpFloorColor, ANCHOR_LEFT_UPPER);
   }
   if(ceilingPrice > 0.0)
   {
      DrawLevel(LINE_PREF + "Ceiling", ceilingPrice, InpCeilingColor, STYLE_SOLID, 2);
      DrawText(LINE_PREF + "TxtCeiling", g_barTime, ceilingPrice,
               c < 0 ? "Ceiling (pivot tertinggi)" : "Ceiling (" + IntegerToString(ceilingPivots) + (g_pickCeiling != 0 ? " pivot, manual)" : (ceilingTouched ? " pivot)" : " pivot di bawahnya)")),
               InpCeilingColor, ANCHOR_LEFT_LOWER);
   }

   if(floorPrice <= 0.0 || ceilingPrice <= 0.0)
   {
      string missing = (floorPrice <= 0.0 && ceilingPrice <= 0.0) ? "Floor dan Ceiling"
                       : (floorPrice <= 0.0 ? "Floor" : "Ceiling");
      DrawStatus(missing + ": tidak ada zona maupun titik pivot yang cocok");
      return true;
   }
   // Garis area, tengah, dan cutloss butuh range yang valid
   if(ceilingPrice <= floorPrice) return true;

   double area = (ceilingPrice - floorPrice) * InpAreaPercent / 100.0;
   DrawLevel(LINE_PREF + "FloorArea", floorPrice + area, InpFloorColor, STYLE_DASH, 1);
   DrawLevel(LINE_PREF + "CeilingArea", ceilingPrice - area, InpCeilingColor, STYLE_DASH, 1);

   double mid = (floorPrice + ceilingPrice) / 2.0;
   DrawLevel(LINE_PREF + "Mid", mid, InpMidColor, STYLE_DASHDOT, 1);
   DrawText(LINE_PREF + "TxtMid", g_barTime, mid, "Tengah", InpMidColor, ANCHOR_LEFT_LOWER);

   double buyCL  = floorPrice - area * InpCutLossPercent / 100.0;
   double sellCL = ceilingPrice + area * InpCutLossPercent / 100.0;
   DrawLevel(LINE_PREF + "BuyCL", buyCL, clrDarkBlue, STYLE_DOT, 1);
   DrawLevel(LINE_PREF + "SellCL", sellCL, clrDarkRed, STYLE_DOT, 1);
   DrawText(LINE_PREF + "TxtBuyCL", g_barTime, buyCL, "CutLoss Buy", clrDarkBlue, ANCHOR_LEFT_UPPER);
   DrawText(LINE_PREF + "TxtSellCL", g_barTime, sellCL, "CutLoss Sell", clrDarkRed, ANCHOR_LEFT_LOWER);
   return true;
}

//+------------------------------------------------------------------+
int OnInit()
{
   if(InpAreaPercent <= 0.0 || InpAreaPercent > 50.0 || InpMaxBase < 1 || InpPivotLeftBars < 0 || InpCutLossPercent < 0.0)
      return(INIT_PARAMETERS_INCORRECT);
   g_barTime = 0;
   g_pickFloor = g_pickCeiling = 0;
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   ObjectsDeleteAll(0, PREF);
}

// Klik label RBR = lantai, label DBD = atap. Klik lagi zona yang sama = otomatis
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if(id != CHARTEVENT_OBJECT_CLICK) return;

   string rbrPref = ZONE_PREF + "T_RBR_";
   string dbdPref = ZONE_PREF + "T_DBD_";
   bool isRbr = (StringFind(sparam, rbrPref) == 0);
   if(!isRbr && StringFind(sparam, dbdPref) != 0) return;

   datetime time = (datetime)StringToInteger(StringSubstr(sparam, StringLen(isRbr ? rbrPref : dbdPref)));
   if(isRbr) g_pickFloor   = (g_pickFloor == time) ? 0 : time;
   else      g_pickCeiling = (g_pickCeiling == time) ? 0 : time;

   if(Rebuild()) ChartRedraw();
}

// Dihitung ulang hanya saat ada candle baru
int OnCalculate(const int rates_total, const int prev_calculated, const int begin, const double &price[])
{
   datetime curBar = iTime(_Symbol, _Period, 0);
   if(curBar == 0) return 0;
   if(curBar == g_barTime && prev_calculated > 0) return rates_total;

   g_barTime = curBar;
   if(!Rebuild())
   {
      g_barTime = 0;
      return 0;
   }
   ChartRedraw();
   return rates_total;
}
