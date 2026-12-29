//+------------------------------------------------------------------+
//|                                       breakout_probability.mq5   |
//|  Konversi MQL5 dari Pine Script "Breakout Probability (Expo)"    |
//|  Karya asli: © Zeiierman                                         |
//|  Lisensi: CC BY-NC-SA 4.0 (non-komersial)                        |
//|  https://creativecommons.org/licenses/by-nc-sa/4.0/              |
//|                                                                  |
//|  Perbedaan statistik dengan versi asli (tanpa look-ahead):       |
//|  - arah backtest dipilih dari data sebelum candle yang dinilai   |
//|  - jarak level dihitung dari close candle sebelumnya             |
//|  - persentase selalu = sentuhan / total candle saat ini          |
//|  - hanya candle yang sudah close yang dihitung                   |
//|                                                                  |
//|  Simulasi trading (win rate):                                    |
//|  - buy stop di high / sell stop di low candle sebelumnya sesuai  |
//|    arah prediksi, order berlaku 1 candle                         |
//|  - SL di sisi seberang candle itu, TP = RR x risiko              |
//|  - spread dihitung, komisi & swap tidak                          |
//|  - satu posisi dalam satu waktu                                  |
//|  - SL dan TP tersentuh di candle yang sama dianggap SL           |
//|  - simulasi kedua: limit order di 50% range candle sebelumnya;   |
//|    di candle entry, TP hanya dihitung jika close melewatinya     |
//+------------------------------------------------------------------+
#property copyright "Original © Zeiierman - CC BY-NC-SA 4.0"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.30"
#property indicator_chart_window
#property indicator_plots 0

#define MAX_LEVELS 5
#define PREFIX     "BOP_"

input group "Settings"
input double InpPerc        = 1.0;      // Percentage Step (%)
input int    InpLines       = 5;        // Number of Lines (1-5)
input bool   InpHideZero    = true;     // Disable 0.00%
input bool   InpShowPanel   = true;     // Show Statistic Panel
input int    InpHistoryBars = 5000;     // Jumlah candle historis (0 = semua)

input group "Simulasi Trading"
input bool   InpShowTrade   = true;     // Tampilkan win rate trading
input double InpRR          = 1.0;      // TP = RR x jarak SL
input int    InpSpreadPts   = -1;       // Spread dalam point (-1 = dari data historis)

input group "Tampilan"
input color  InpUpColor     = clrGreen; // Warna level atas
input color  InpDnColor     = clrRed;   // Warna level bawah
input bool   InpFill        = true;     // BG Color
input int    InpLineBars    = 1;        // Panjang garis (candle)
input bool   InpChartShift  = true;     // Aktifkan Chart Shift agar label terlihat

input group "Alert"
input bool   InpAlertOn     = false;    // Aktifkan alert tiap candle baru
input bool   InpAlertTicker = true;     // Ticker ID
input bool   InpAlertPrice  = true;     // High/Low Price
input bool   InpAlertBias   = true;     // Bullish/Bearish Bias
input bool   InpAlertPerc   = true;     // Bullish/Bearish Percentage

//--- kolom statistik: 0 = green->high, 1 = green->low, 2 = red->high, 3 = red->low
struct Sim
  {
   int    posDir;               // 1 = buy, -1 = sell, 0 = tidak ada posisi
   double posFill;              // harga terisi
   double posSl;
   double posTp;
   double posRisk;              // jarak rencana entry ke SL (= 1R)
   int    wins;
   int    losses;
   double netR;                 // total hasil dalam kelipatan risiko
  };

struct Stats
  {
   int    hit[MAX_LEVELS][4];   // jumlah level tersentuh
   int    greenCount;
   int    redCount;
   int    wins;
   int    losses;
   Sim    stopSim;              // stop order di high/low
   Sim    limitSim;             // limit order di tengah candle
  };

Stats    g_stats;            // hanya berisi candle yang sudah close
datetime g_lastClosed = 0;   // candle close terakhir yang sudah dihitung
datetime g_alertBar   = 0;
int      g_lines      = MAX_LEVELS;

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpPerc < 0 || InpRR <= 0)
      return(INIT_PARAMETERS_INCORRECT);

   g_lines = (int)MathMax(1, MathMin(MAX_LEVELS, InpLines));
   ZeroMemory(g_stats);
   g_lastClosed = 0;
   g_alertBar   = 0;

   if(InpChartShift)
      ChartSetInteger(0, CHART_SHIFT, true);

   IndicatorSetString(INDICATOR_SHORTNAME, "Breakout Probability (Expo)");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, PREFIX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Probabilitas (%) satu level dari data yang sudah terkumpul       |
//+------------------------------------------------------------------+
double Pct(const Stats &s, const int k, const int col)
  {
   int total = (col < 2) ? s.greenCount : s.redCount;
   return(total > 0 ? (double)s.hit[k][col] / total * 100.0 : 0.0);
  }

//+------------------------------------------------------------------+
//| Tutup posisi simulasi jika SL / TP tersentuh di candle ini.      |
//| Harga chart = Bid, posisi sell ditutup di Ask (Bid + spread).    |
//| tpPx = harga terjauh yang boleh dipakai untuk mengecek TP.       |
//+------------------------------------------------------------------+
void CheckExit(Sim &t, const double openPx, const double highPx,
               const double lowPx, const double tpPx,
               const double spr, const bool entryBar)
  {
   if(t.posDir == 0)
      return;

   bool   buy = (t.posDir > 0);
   bool   slHit = buy ? lowPx <= t.posSl : highPx + spr >= t.posSl;
   bool   tpHit = buy ? tpPx >= t.posTp : tpPx + spr <= t.posTp;
   double exitPx;

   if(slHit)   // SL didahulukan (urutan di dalam candle tidak diketahui)
     {
      exitPx = t.posSl;
      if(!entryBar)   // gap melewati SL: terisi di harga open
         exitPx = buy ? MathMin(openPx, t.posSl) : MathMax(openPx + spr, t.posSl);
     }
   else
      if(tpHit)
         exitPx = t.posTp;
      else
         return;

   double r = (buy ? exitPx - t.posFill : t.posFill - exitPx) / t.posRisk;
   t.netR += r;
   if(r > 0)
      t.wins++;
   else
      t.losses++;
   t.posDir = 0;
  }

//+------------------------------------------------------------------+
void OpenPosition(Sim &t, const int dir, const double entry,
                  const double fill, const double sl)
  {
   t.posDir  = dir;
   t.posFill = fill;
   t.posSl   = sl;
   t.posRisk = MathAbs(entry - sl);
   t.posTp   = entry + dir * InpRR * t.posRisk;
  }

//+------------------------------------------------------------------+
//| Stop order di high/low, dipasang saat candle i dibuka            |
//+------------------------------------------------------------------+
void SimulateStop(Sim &t, const int dir, const double openPx,
                  const double highPx, const double lowPx,
                  const double prevHigh, const double prevLow, const double spr)
  {
   if(t.posDir != 0)   // masih ada posisi: kelola saja, tidak buka baru
     {
      CheckExit(t, openPx, highPx, lowPx, t.posDir > 0 ? highPx : lowPx, spr, false);
      return;
     }
   if(dir == 0 || prevHigh <= prevLow)
      return;

   double entry  = (dir > 0) ? prevHigh : prevLow;
   double sl     = (dir > 0) ? prevLow  : prevHigh;
   bool   filled = (dir > 0) ? highPx + spr >= entry : lowPx <= entry;
   if(!filled)
      return;

   double fill = (dir > 0) ? MathMax(openPx + spr, entry) : MathMin(openPx, entry);
   OpenPosition(t, dir, entry, fill, sl);
   // TP searah breakout, pasti terjadi setelah order terisi
   CheckExit(t, openPx, highPx, lowPx, dir > 0 ? highPx : lowPx, spr, true);
  }

//+------------------------------------------------------------------+
//| Limit order di tengah candle sebelumnya                          |
//+------------------------------------------------------------------+
void SimulateLimit(Sim &t, const int dir, const double openPx,
                   const double highPx, const double lowPx, const double closePx,
                   const double prevHigh, const double prevLow, const double spr)
  {
   if(t.posDir != 0)
     {
      CheckExit(t, openPx, highPx, lowPx, t.posDir > 0 ? highPx : lowPx, spr, false);
      return;
     }
   if(dir == 0 || prevHigh <= prevLow)
      return;

   double entry = (prevHigh + prevLow) / 2.0;
   double sl    = (dir > 0) ? prevLow : prevHigh;

   // harga open sudah melewati level: limit order tidak bisa dipasang
   if((dir > 0 && openPx + spr <= entry) || (dir < 0 && openPx >= entry))
      return;
   bool filled = (dir > 0) ? lowPx + spr <= entry : highPx >= entry;
   if(!filled)
      return;

   OpenPosition(t, dir, entry, entry, sl);
   // high/low searah TP bisa terjadi sebelum terisi, jadi pakai close
   CheckExit(t, openPx, highPx, lowPx, closePx, spr, true);
  }

//+------------------------------------------------------------------+
//| Statistik satu candle close (i >= 1) terhadap candle sebelumnya  |
//+------------------------------------------------------------------+
void ProcessBar(Stats &s, const int i,
                const double &open[], const double &high[],
                const double &low[], const double &close[],
                const int &spread[])
  {
   bool green = close[i - 1] > open[i - 1];
   bool red   = close[i - 1] < open[i - 1];
   int  base  = green ? 0 : 2;

//--- Backtest: diprediksi DULU, sebelum hasil candle ini masuk statistik
   int dir = 0;
   if((green ? s.greenCount : s.redCount) > 0)
     {
      dir = (Pct(s, 0, base) >= Pct(s, 0, base + 1)) ? 1 : -1;
      bool win = (dir > 0) ? high[i] >= high[i - 1] : low[i] <= low[i - 1];
      if(win)
         s.wins++;
      else
         s.losses++;
     }

   double spr = (InpSpreadPts >= 0 ? InpSpreadPts : spread[i]) * _Point;
   SimulateStop(s.stopSim, dir, open[i], high[i], low[i], high[i - 1], low[i - 1], spr);
   SimulateLimit(s.limitSim, dir, open[i], high[i], low[i], close[i],
                 high[i - 1], low[i - 1], spr);

//--- baru statistik diperbarui (doji tidak masuk kelompok mana pun)
   if(!green && !red)
      return;

   if(green)
      s.greenCount++;
   else
      s.redCount++;

   double step = close[i - 1] * (InpPerc / 100.0);

   for(int k = 0; k < MAX_LEVELS; k++)
     {
      if(high[i] >= high[i - 1] + step * k)
         s.hit[k][base]++;
      if(low[i] <= low[i - 1] - step * k)
         s.hit[k][base + 1]++;
     }
  }

//+------------------------------------------------------------------+
//| Helper objek                                                     |
//+------------------------------------------------------------------+
void SetCommon(const string name)
  {
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void DrawLine(const string name, const datetime t1, const datetime t2,
              const double price, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      ObjectSetInteger(0, name, OBJPROP_WIDTH, 2);
      SetCommon(name);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectMove(0, name, 0, t1, price);
   ObjectMove(0, name, 1, t2, price);
  }

void DrawText(const string name, const datetime t, const double price,
              const string text, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
      ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
      SetCommon(name);
     }
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectMove(0, name, 0, t, price);
  }

// MT5 tidak punya transparansi untuk rectangle, jadi warna dicampur background
color Blend(const color fg, const double opacity)
  {
   color bg = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   int r = (int)MathRound((fg & 0xFF)         * opacity + (bg & 0xFF)         * (1 - opacity));
   int g = (int)MathRound(((fg >> 8) & 0xFF)  * opacity + ((bg >> 8) & 0xFF)  * (1 - opacity));
   int b = (int)MathRound(((fg >> 16) & 0xFF) * opacity + ((bg >> 16) & 0xFF) * (1 - opacity));
   return((color)(r | (g << 8) | (b << 16)));
  }

void DrawFill(const string name, const datetime t1, const datetime t2,
              const double p1, const double p2, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      SetCommon(name);
     }
   ObjectSetInteger(0, name, OBJPROP_COLOR, Blend(clr, 0.20));
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
  }

//+------------------------------------------------------------------+
//| Garis, label, dan warna latar tiap level                         |
//+------------------------------------------------------------------+
int DrawLevels(const Stats &s, const bool green,
               const datetime t1, const datetime t2,
               const double prevHigh, const double prevLow, const double step)
  {
   int  base = green ? 0 : 2;
   int  sec  = PeriodSeconds();
   int  visibleCount = 0;
   bool visible[MAX_LEVELS];
   ArrayInitialize(visible, false);

   for(int i = 0; i < MAX_LEVELS; i++)
     {
      string id = IntegerToString(i);
      visible[i] = i < g_lines &&
                   (!InpHideZero || MathMin(Pct(s, i, base), Pct(s, i, base + 1)) > 0);

      if(!visible[i])
        {
         ObjectDelete(0, PREFIX + "LH" + id);
         ObjectDelete(0, PREFIX + "LL" + id);
         ObjectDelete(0, PREFIX + "TH" + id);
         ObjectDelete(0, PREFIX + "TL" + id);
         continue;
        }

      visibleCount++;
      double hi = prevHigh + step * i;
      double lo = prevLow  - step * i;
      DrawLine(PREFIX + "LH" + id, t1, t2, hi, InpUpColor);
      DrawLine(PREFIX + "LL" + id, t1, t2, lo, InpDnColor);
      DrawText(PREFIX + "TH" + id, t2 + sec, hi,
               DoubleToString(Pct(s, i, base), 2) + "%", InpUpColor);
      DrawText(PREFIX + "TL" + id, t2 + sec, lo,
               DoubleToString(Pct(s, i, base + 1), 2) + "%", InpDnColor);
     }

   for(int i = 0; i < MAX_LEVELS - 1; i++)
     {
      string id = IntegerToString(i);
      if(InpFill && visible[i] && visible[i + 1])
        {
         DrawFill(PREFIX + "FH" + id, t1, t2,
                  prevHigh + step * i, prevHigh + step * (i + 1), InpUpColor);
         DrawFill(PREFIX + "FL" + id, t1, t2,
                  prevLow - step * i, prevLow - step * (i + 1), InpDnColor);
        }
      else
        {
         ObjectDelete(0, PREFIX + "FH" + id);
         ObjectDelete(0, PREFIX + "FL" + id);
        }
     }

   return(visibleCount);
  }

//+------------------------------------------------------------------+
//| Empat baris panel untuk satu simulasi                            |
//+------------------------------------------------------------------+
void SimRows(const Sim &t, const string title, const string info, const int at,
             string &text[], string &tips[], color &clr[])
  {
   int    trades = t.wins + t.losses;
   double wr     = trades > 0 ? (double)t.wins / trades * 100.0 : 0.0;
   color  fg     = (color)ChartGetInteger(0, CHART_COLOR_FOREGROUND);

   text[at]     = "--- " + title + " ---";
   text[at + 1] = "Trade: " + IntegerToString(trades) +
                  " (W " + IntegerToString(t.wins) +
                  " / L " + IntegerToString(t.losses) + ")";
   text[at + 2] = "Win rate: " + DoubleToString(wr, 2) + "% (impas " +
                  DoubleToString(100.0 / (1.0 + InpRR), 1) + "%)";
   text[at + 3] = "Net: " + (t.netR > 0 ? "+" : "") + DoubleToString(t.netR, 1) + " R";
   tips[at]     = info + ", SL di sisi seberang, TP = " +
                  DoubleToString(InpRR, 1) + " R";
   tips[at + 1] = "Jumlah posisi simulasi yang sudah tertutup";
   tips[at + 2] = "Impas = win rate minimal agar tidak rugi pada RR ini";
   tips[at + 3] = "Total hasil, 1 R = risiko satu posisi";
   clr[at]      = clrGray;
   clr[at + 1]  = fg;
   clr[at + 2]  = fg;
   clr[at + 3]  = t.netR >= 0 ? clrGreen : clrRed;
  }

//+------------------------------------------------------------------+
//| Panel statistik di kanan atas                                    |
//+------------------------------------------------------------------+
void DrawPanel(const Stats &s)
  {
   int    total = s.wins + s.losses;
   double wr    = total > 0 ? (double)s.wins / total * 100.0 : 0.0;

   string bgName = PREFIX + "PANEL";
   if(ObjectFind(0, bgName) < 0)
     {
      ObjectCreate(0, bgName, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, bgName, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
      ObjectSetInteger(0, bgName, OBJPROP_XDISTANCE, 230);
      ObjectSetInteger(0, bgName, OBJPROP_YDISTANCE, 20);
      ObjectSetInteger(0, bgName, OBJPROP_XSIZE, 220);
      ObjectSetInteger(0, bgName, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, bgName, OBJPROP_COLOR, clrGray);
      SetCommon(bgName);
     }
   ObjectSetInteger(0, bgName, OBJPROP_BGCOLOR,
                    ChartGetInteger(0, CHART_COLOR_BACKGROUND));

   int rows = InpShowTrade ? 11 : 3;
   ObjectSetInteger(0, bgName, OBJPROP_YSIZE, rows * 19 + 8);

   color  fg     = (color)ChartGetInteger(0, CHART_COLOR_FOREGROUND);

   string text[11], tips[11];
   color  clr[11];
   text[0] = "WIN: "  + IntegerToString(s.wins);
   text[1] = "LOSS: " + IntegerToString(s.losses);
   text[2] = "Profitability: " + DoubleToString(wr, 2) + "%";
   tips[0] = "Number of times price has reached the first highest percentage level";
   tips[1] = "Number of times price failed to reach the first highest percentage level";
   tips[2] = "Win/Loss ratio";
   clr[0]  = clrGreen;
   clr[1]  = clrRed;
   clr[2]  = fg;

   SimRows(s.stopSim, "Stop di High/Low", "Entry stop di high/low sebelumnya",
           3, text, tips, clr);
   SimRows(s.limitSim, "Limit di Tengah", "Entry limit di 50% candle sebelumnya",
           7, text, tips, clr);

   for(int i = 0; i < rows; i++)
     {
      string name = PREFIX + "ROW" + IntegerToString(i);
      if(ObjectFind(0, name) < 0)
        {
         ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
         ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_RIGHT_UPPER);
         ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_UPPER);
         ObjectSetInteger(0, name, OBJPROP_XDISTANCE, 120);
         ObjectSetInteger(0, name, OBJPROP_YDISTANCE, 24 + i * 19);
         ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 10);
         SetCommon(name);
        }
      ObjectSetString(0, name, OBJPROP_TEXT, text[i]);
      ObjectSetString(0, name, OBJPROP_TOOLTIP, tips[i]);
      ObjectSetInteger(0, name, OBJPROP_COLOR, clr[i]);
     }
  }

//+------------------------------------------------------------------+
void SendBarAlert(const Stats &s, const bool green,
                  const double prevHigh, const double prevLow)
  {
   int    base    = green ? 0 : 2;
   double highPct = Pct(s, 0, base);
   double lowPct  = Pct(s, 0, base + 1);
   string msg     = "";

   if(InpAlertTicker)
      msg += _Symbol + "\n";
   if(InpAlertPrice)
      msg += "High Price: " + DoubleToString(prevHigh, _Digits) +
             " | Low Price: " + DoubleToString(prevLow, _Digits) + "\n";
   if(InpAlertBias)
      msg += "BIAS: " + (highPct >= lowPct ? "BULLISH" : "BEARISH") + "\n";
   if(InpAlertPerc)
      msg += "Percentage: High: " + DoubleToString(highPct, 2) + "%" +
             " | Low: " + DoubleToString(lowPct, 2) + "%";

   if(msg != "")
      Alert(msg);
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
   if(rates_total < 3)
      return(0);

   int last  = rates_total - 1;   // candle berjalan
   int first = 1;
   if(InpHistoryBars > 0)
      first = (int)MathMax(1, rates_total - InpHistoryBars);

   if(prev_calculated == 0)
     {
      ZeroMemory(g_stats);
      g_lastClosed = 0;
     }

//--- akumulasi candle close yang belum dihitung
   int start = last;
   while(start > first && time[start - 1] > g_lastClosed)
      start--;
   for(int i = start; i < last; i++)
      ProcessBar(g_stats, i, open, high, low, close, spread);
   g_lastClosed = time[last - 1];

//--- level dan jaraknya tetap selama candle berjalan
   bool   green = close[last - 1] > open[last - 1];
   double step  = close[last - 1] * (InpPerc / 100.0);
   int    back  = (int)MathMax(1, MathMin(last, InpLineBars));

   int shown = DrawLevels(g_stats, green, time[last - back], time[last],
                          high[last - 1], low[last - 1], step);

   if(InpShowPanel)
      DrawPanel(g_stats);

//--- alert sekali per candle baru, tidak saat indikator baru dipasang
   if(time[last] != g_alertBar)
     {
      if(InpAlertOn && g_alertBar != 0 && prev_calculated > 0 && shown > 0)
         SendBarAlert(g_stats, green, high[last - 1], low[last - 1]);
      g_alertBar = time[last];
     }

   ChartRedraw();
   return(rates_total);
  }
//+------------------------------------------------------------------+
