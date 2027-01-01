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
input double InpAreaPercent = 25.0;  // Lebar area lantai/atap (% dari range)
input int    InpMinPivots   = 1;     // Minimal titik pivot di tiap area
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
// Pivot yang terbentuk sebelum zonanya ada tidak dihitung
int CountInArea(const Pivot &pivots[], const datetime since, const double from, const double to)
{
   int count = 0;
   for(int i = ArraySize(pivots) - 1; i >= 0; i--)
      if(pivots[i].time >= since && pivots[i].price >= from && pivots[i].price <= to) count++;
   return count;
}

// Floor = distal RBR, Ceiling = distal DBD. Dipilih pasangan dengan range tersempit yang mengapit
// harga dan punya cukup pivot di area lantai (pivot buy) serta area atap (pivot sell).
// Sisi yang dipilih user lewat klik tidak disyaratkan harga maupun pivot
bool FindRange(const Zone &rbr[], const Zone &dbd[], const Pivot &pivotBuy[], const Pivot &pivotSell[],
               const double price, double &floorPrice, double &ceilingPrice, int &floorPivots, int &ceilingPivots)
{
   double best = DBL_MAX;
   for(int f = 0; f < ArraySize(rbr); f++)
   {
      double bottom = rbr[f].low;
      bool pickedF = (rbr[f].time == g_pickFloor);
      if(g_pickFloor != 0 && !pickedF) continue;
      if(!pickedF && bottom >= price) continue;
      for(int c = 0; c < ArraySize(dbd); c++)
      {
         double top = dbd[c].high;
         double range = top - bottom;
         bool pickedC = (dbd[c].time == g_pickCeiling);
         if(g_pickCeiling != 0 && !pickedC) continue;
         if(!pickedC && top <= price) continue;
         if(range <= 0.0 || range >= best) continue;

         double area = range * InpAreaPercent / 100.0;
         int nBuy  = CountInArea(pivotBuy, rbr[f].since, bottom, bottom + area);
         int nSell = CountInArea(pivotSell, dbd[c].since, top - area, top);
         if((!pickedF && nBuy < InpMinPivots) || (!pickedC && nSell < InpMinPivots)) continue;

         best = range;
         floorPrice    = bottom;
         ceilingPrice  = top;
         floorPivots   = nBuy;
         ceilingPivots = nSell;
      }
   }
   return (best < DBL_MAX);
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

   double floorPrice = 0.0, ceilingPrice = 0.0;
   int floorPivots = 0, ceilingPivots = 0;
   // Memakai close candle terakhir supaya garis tidak berubah di tengah candle
   if(!FindRange(rbr, dbd, pivotBuy, pivotSell, rates[1].close, floorPrice, ceilingPrice, floorPivots, ceilingPivots))
   {
      // Tanpa pasangan, sisi pilihan user tetap digambar sendiri
      int f = FindZone(rbr, g_pickFloor);
      int c = FindZone(dbd, g_pickCeiling);
      if(f >= 0) DrawLevel(LINE_PREF + "Floor", rbr[f].low, InpFloorColor, STYLE_SOLID, 2);
      if(c >= 0) DrawLevel(LINE_PREF + "Ceiling", dbd[c].high, InpCeilingColor, STYLE_SOLID, 2);
      DrawStatus("Floor/Ceiling: belum ada pasangan RBR + DBD dengan pivot di area "
                 + DoubleToString(InpAreaPercent, 0) + "%");
      return true;
   }

   double area = (ceilingPrice - floorPrice) * InpAreaPercent / 100.0;
   DrawLevel(LINE_PREF + "Floor", floorPrice, InpFloorColor, STYLE_SOLID, 2);
   DrawLevel(LINE_PREF + "Ceiling", ceilingPrice, InpCeilingColor, STYLE_SOLID, 2);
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

   DrawText(LINE_PREF + "TxtFloor", g_barTime, floorPrice,
            "Floor (" + IntegerToString(floorPivots) + (g_pickFloor != 0 ? " pivot, manual)" : " pivot)"), InpFloorColor, ANCHOR_LEFT_UPPER);
   DrawText(LINE_PREF + "TxtCeiling", g_barTime, ceilingPrice,
            "Ceiling (" + IntegerToString(ceilingPivots) + (g_pickCeiling != 0 ? " pivot, manual)" : " pivot)"), InpCeilingColor, ANCHOR_LEFT_LOWER);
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
