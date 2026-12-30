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
//|  - limit order di retracement 50% dan 61.8% candle sebelumnya;   |
//|    di candle entry, TP hanya dihitung jika close melewatinya     |
//|  - pembanding (InpFilterMode):                                   |
//|    pola  = entry searah engulfing / pin bar, doji tidak diambil  |
//|    EMA   = buy hanya di atas EMA, sell hanya di bawah EMA        |
//+------------------------------------------------------------------+
#property copyright "Original © Zeiierman - CC BY-NC-SA 4.0"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.90"
#property indicator_chart_window
#property indicator_plots 0

#define MAX_LEVELS 5
enum ENUM_BOP_FILTER
  {
   BOP_FILTER_PATTERN,   // Engulfing + Reversal (doji no trade)
   BOP_FILTER_EMA        // Filter EMA
  };

enum ENUM_BOP_CORNER
  {
   BOP_LEFT_UPPER,    // Kiri atas
   BOP_LEFT_LOWER,    // Kiri bawah
   BOP_RIGHT_UPPER,   // Kanan atas
   BOP_RIGHT_LOWER    // Kanan bawah
  };

#define PREFIX     "BOP_"
#define FONT_TEXT  "Arial"
#define FONT_BOLD  "Arial Bold"
#define FONT_SIZE  9

input group "Settings"
input double InpPerc        = 0.05;      // Percentage Step (%)
input int    InpLines       = 3;        // Number of Lines (1-5)
input bool   InpHideZero    = true;     // Disable 0.00%
input bool   InpShowPanel   = true;     // Show Statistic Panel
input bool   InpPanelDark   = true;     // Panel tema gelap (false = terang)
input bool   InpPanelCompact = true;    // Panel ringkas (persentase + sinyal)
input ENUM_BOP_CORNER InpPanelCorner = BOP_LEFT_LOWER; // Posisi panel
input int    InpHistoryBars = 5000;     // Jumlah candle historis (0 = semua)

input group "Simulasi Trading"
input bool   InpShowTrade   = true;     // Tampilkan win rate trading
input double InpRR          = 1.0;      // TP = RR x jarak SL
input int    InpSpreadPts   = -1;       // Spread dalam point (-1 = dari data historis)
input ENUM_BOP_FILTER InpFilterMode = BOP_FILTER_PATTERN; // Tabel pembanding
input int    InpEmaPeriod   = 200;      // Periode EMA (mode Filter EMA)
input double InpDojiPct     = 10.0;     // Doji jika body <= % range
input double InpPinPct      = 60.0;     // Pin bar jika ekor >= % range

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
   // 0-2 tanpa filter, 3-5 pembanding; urutan: stop, 50%, 61.8%
   Sim    sim[6];
  };

Stats    g_stats;            // hanya berisi candle yang sudah close
datetime g_lastClosed = 0;   // candle close terakhir yang sudah dihitung
datetime g_alertBar   = 0;
int      g_lines      = MAX_LEVELS;
int      g_emaHandle  = INVALID_HANDLE;

//--- posisi panel dan data terakhir, untuk digambar ulang saat chart diubah
int      g_panelBaseX = 0;
int      g_panelOffY  = 0;
bool     g_panelReady = false;
bool     g_green      = false;
int      g_pattern    = 0;
string   g_signal     = " ";

//+------------------------------------------------------------------+
int OnInit()
  {
   if(InpPerc < 0 || InpRR <= 0 || InpEmaPeriod < 1)
      return(INIT_PARAMETERS_INCORRECT);

   g_emaHandle = iMA(_Symbol, _Period, InpEmaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   if(g_emaHandle == INVALID_HANDLE)
      return(INIT_FAILED);

   g_lines = (int)MathMax(1, MathMin(MAX_LEVELS, InpLines));
   ZeroMemory(g_stats);
   g_lastClosed = 0;
   g_alertBar   = 0;
   g_panelReady = false;

   if(InpChartShift)
      ChartSetInteger(0, CHART_SHIFT, true);

   IndicatorSetString(INDICATOR_SHORTNAME, "Breakout Probability (Expo)");
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   IndicatorRelease(g_emaHandle);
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
//| Limit order di retracement candle sebelumnya (0.5 = tengah)      |
//+------------------------------------------------------------------+
void SimulateLimit(Sim &t, const int dir, const double openPx,
                   const double highPx, const double lowPx, const double closePx,
                   const double prevHigh, const double prevLow, const double spr,
                   const double retrace)
  {
   if(t.posDir != 0)
     {
      CheckExit(t, openPx, highPx, lowPx, t.posDir > 0 ? highPx : lowPx, spr, false);
      return;
     }
   if(dir == 0 || prevHigh <= prevLow)
      return;

   double range = prevHigh - prevLow;
   double entry = (dir > 0) ? prevHigh - retrace * range : prevLow + retrace * range;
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
//| Pola candle j (j >= 1): 1 = bullish, -1 = bearish, 0 = no trade  |
//+------------------------------------------------------------------+
int PatternDir(const int j, const double &open[], const double &high[],
               const double &low[], const double &close[], string &name)
  {
   double range = high[j] - low[j];
   double body  = MathAbs(close[j] - open[j]);
   if(range <= 0 || body <= range * InpDojiPct / 100.0)
     {
      name = "doji";
      return(0);
     }

//--- engulfing: warna berlawanan, body lebih besar, close melewati open
   double prevBody = MathAbs(close[j - 1] - open[j - 1]);
   bool   prevReal = prevBody > (high[j - 1] - low[j - 1]) * InpDojiPct / 100.0;
   if(prevReal && body > prevBody)
     {
      name = "engulfing";
      if(close[j] > open[j] && close[j - 1] < open[j - 1] && close[j] >= open[j - 1])
         return(1);
      if(close[j] < open[j] && close[j - 1] > open[j - 1] && close[j] <= open[j - 1])
         return(-1);
     }

//--- reversal: pin bar (hammer / shooting star)
   name = "pin bar";
   if(MathMin(open[j], close[j]) - low[j] >= range * InpPinPct / 100.0)
      return(1);
   if(high[j] - MathMax(open[j], close[j]) >= range * InpPinPct / 100.0)
      return(-1);

   name = "bukan pola";
   return(0);
  }

//+------------------------------------------------------------------+
//| Statistik satu candle close (i >= 1) terhadap candle sebelumnya  |
//+------------------------------------------------------------------+
void ProcessBar(Stats &s, const int i,
                const double &open[], const double &high[],
                const double &low[], const double &close[],
                const int &spread[], const double emaPrev)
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
   int dirFilter = 0;
   if(InpFilterMode == BOP_FILTER_PATTERN)
     {
      string name;
      if(i >= 2)
         dirFilter = PatternDir(i - 1, open, high, low, close, name);
     }
   else
      if(i > InpEmaPeriod)   // EMA belum matang di awal data
        {
         if(dir > 0 && close[i - 1] > emaPrev)
            dirFilter = 1;
         if(dir < 0 && close[i - 1] < emaPrev)
            dirFilter = -1;
        }

   for(int f = 0; f < 2; f++)
     {
      int d = (f == 0) ? dir : dirFilter;
      SimulateStop(s.sim[f * 3], d, open[i], high[i], low[i],
                   high[i - 1], low[i - 1], spr);
      SimulateLimit(s.sim[f * 3 + 1], d, open[i], high[i], low[i], close[i],
                    high[i - 1], low[i - 1], spr, 0.5);
      SimulateLimit(s.sim[f * 3 + 2], d, open[i], high[i], low[i], close[i],
                    high[i - 1], low[i - 1], spr, 0.618);
     }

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
//| Panel statistik di kanan atas                                    |
//+------------------------------------------------------------------+
void PlacePanel(const int width, const int height,
                const int right, const int top, const int margin)
  {
   int chartW = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int chartH = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS, 0);
   bool isRight = (InpPanelCorner == BOP_RIGHT_UPPER || InpPanelCorner == BOP_RIGHT_LOWER);
   bool isLower = (InpPanelCorner == BOP_LEFT_LOWER  || InpPanelCorner == BOP_RIGHT_LOWER);

   int x = isRight ? (int)MathMax(0, chartW - width - margin) : margin;
   int y = isLower ? (int)MathMax(0, chartH - height - margin) : top;
   g_panelBaseX = x + right + width;
   g_panelOffY  = y - top;
  }

void PanelRect(const string id, const int xRight, const int y,
               const int w, const int h, const color bg, const color border)
  {
   string name = PREFIX + id;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      SetCommon(name);
     }
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, g_panelBaseX - xRight - w);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y + g_panelOffY);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, name, OBJPROP_COLOR, border);
  }

void PanelText(const string id, const int xRight, const int y,
               const string text, const color clr, const string tip,
               const ENUM_ANCHOR_POINT anchor, const bool bold = false)
  {
   string name = PREFIX + id;
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, FONT_SIZE);
      SetCommon(name);
     }
   ObjectSetString(0, name, OBJPROP_FONT, bold ? FONT_BOLD : FONT_TEXT);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, g_panelBaseX - xRight);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y + g_panelOffY);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tip);
  }

//+------------------------------------------------------------------+
//| Panel ringkas: peluang level pertama + sinyal pola               |
//+------------------------------------------------------------------+
void DrawCompactPanel(const double highPct, const double lowPct,
                      const string signal, const int signalDir)
  {
   color cBg    = InpPanelDark ? C'17,24,39'    : C'255,255,255';
   color cLine  = InpPanelDark ? C'45,55,72'    : C'226,232,240';
   color cText  = InpPanelDark ? C'243,244,246' : C'17,24,39';
   color cMuted = InpPanelDark ? C'148,163,184' : C'100,116,139';
   color cUp    = InpPanelDark ? C'52,211,153'  : C'5,150,105';
   color cDown  = InpPanelDark ? C'248,113,113' : C'220,38,38';

   uint tw = 0, th = 0;
   TextSetFont(FONT_BOLD, -FONT_SIZE * 10);
   TextGetSize("Sinyal: NO TRADE (bukan pola)", tw, th);

   int pad    = (int)th;
   int rowH   = (int)MathRound(th * 1.5);
   int width  = (int)tw + 2 * pad;
   int right  = (int)th / 2;
   int top    = (int)th * 2;
   int xLabel = right + width - pad;
   int xValue = right + pad;

   PlacePanel(width, 3 * rowH + 2 * pad, right, top, right);
   PanelRect("PANEL", right, top, width, 3 * rowH + 2 * pad, cBg, cLine);

   int    y   = top + pad;
   string tip = "Peluang menyentuh high / low candle sebelumnya";
   PanelText("L1", xLabel, y, "Tembus high", cMuted, tip, ANCHOR_LEFT_UPPER);
   PanelText("V1", xValue, y, DoubleToString(highPct, 1) + "%", cUp, tip,
             ANCHOR_RIGHT_UPPER, true);
   y += rowH;
   PanelText("L2", xLabel, y, "Tembus low", cMuted, tip, ANCHOR_LEFT_UPPER);
   PanelText("V2", xValue, y, DoubleToString(lowPct, 1) + "%", cDown, tip,
             ANCHOR_RIGHT_UPPER, true);
   y += rowH;
   PanelText("SIGNAL", xLabel, y, signal,
             signalDir > 0 ? cUp : signalDir < 0 ? cDown : cMuted,
             "Pola pada candle terakhir yang sudah close",
             ANCHOR_LEFT_UPPER, true);
  }

string Percent(const int part, const int total)
  {
   return(DoubleToString(total > 0 ? 100.0 * part / total : 0.0, 1) + "%");
  }

void DrawPanel(const Stats &s, const string signal, const int signalDir)
  {
//--- palet
   color cBg    = InpPanelDark ? C'17,24,39'    : C'255,255,255';
   color cLine  = InpPanelDark ? C'45,55,72'    : C'226,232,240';
   color cText  = InpPanelDark ? C'243,244,246' : C'17,24,39';
   color cMuted = InpPanelDark ? C'148,163,184' : C'100,116,139';
   color cUp    = InpPanelDark ? C'52,211,153'  : C'5,150,105';
   color cDown  = InpPanelDark ? C'248,113,113' : C'220,38,38';

//--- ukuran mengikuti teks asli, jadi tetap rapi di layar DPI tinggi
   uint tw = 0, th = 0;
   TextSetFont(FONT_BOLD, -FONT_SIZE * 10);
   TextGetSize("BREAKOUT PROBABILITY", tw, th);
   int titleW = (int)tw;
   TextGetSize("Engulf/Reversal", tw, th);
   int labelW = (int)tw;
   TextGetSize("0000/0000", tw, th);
   int colW   = (int)tw;

   int pad    = (int)th;
   int rowH   = (int)MathRound(th * 1.5);
   int gap    = (int)th;
   int width  = (int)MathMax(labelW + 3 * (gap + colW), titleW) + 2 * pad;
   int right  = (int)th / 2;                  // jarak dari tepi kanan chart
   int top    = (int)th * 2;                  // di bawah nama EA
   int xLabel = right + width - pad;          // tepi kiri isi panel
   int xEdge  = right + pad;                  // tepi kanan isi panel
   int rows   = InpShowTrade ? 15 : 3;
   int height = rows * rowH + 2 * pad + (InpShowTrade ? 2 * pad : 0);

   PlacePanel(width, height, right, top, right);
   PanelRect("PANEL", right, top, width, height, cBg, cLine);

//--- ringkasan level
   int y     = top + pad;
   int total = s.wins + s.losses;
   PanelText("TITLE", xLabel, y, "BREAKOUT PROBABILITY", cText, "",
             ANCHOR_LEFT_UPPER, true);
   y += rowH;
   PanelText("L1", xLabel, y, "Profitability", cMuted, "Win/Loss ratio",
             ANCHOR_LEFT_UPPER);
   PanelText("V1", xEdge, y, Percent(s.wins, total), cText, "Win/Loss ratio",
             ANCHOR_RIGHT_UPPER, true);
   y += rowH;
   string tip = "Level pertama tersentuh / gagal tersentuh";
   PanelText("L2", xLabel, y, "Win / Loss", cMuted, tip, ANCHOR_LEFT_UPPER);
   PanelText("V2", xEdge, y,
             IntegerToString(s.wins) + " / " + IntegerToString(s.losses),
             cText, tip, ANCHOR_RIGHT_UPPER);

   if(!InpShowTrade)
      return;

//--- tabel simulasi: tanpa filter vs filter EMA
   double breakEven = 100.0 / (1.0 + InpRR);
   string cols[3] = {"STOP", "L 50%", "L 61.8%"};
   string tips[3] = {"Entry stop di high/low candle sebelumnya",
                     "Entry limit di retracement 50% candle sebelumnya",
                     "Entry limit di retracement 61.8% candle sebelumnya"};
   string labels[4] = {"Trade", "Win rate", "Net (R)", "R / trade"};
   int    xCol[3];
   xCol[2] = xEdge;
   xCol[1] = xCol[2] + colW + gap;
   xCol[0] = xCol[1] + colW + gap;
   y += rowH;

   for(int f = 0; f < 2; f++)
     {
      string fid = IntegerToString(f);
      PanelRect("SEP" + fid, right + pad, y + pad / 2,
                width - 2 * pad, 1, cLine, cLine);
      y += pad;
      PanelText("H" + fid, xLabel, y,
                f == 0 ? "Tanpa filter" :
                InpFilterMode == BOP_FILTER_PATTERN ? "Engulf/Reversal" :
                "Filter EMA " + IntegerToString(InpEmaPeriod),
                cText, "", ANCHOR_LEFT_UPPER, true);
      for(int c = 0; c < 3; c++)
         PanelText("H" + fid + IntegerToString(c), xCol[c], y, cols[c],
                   cMuted, tips[c], ANCHOR_RIGHT_UPPER, true);

      for(int i = 0; i < 4; i++)
        {
         y += rowH;
         string id = fid + IntegerToString(i);
         PanelText("T" + id, xLabel, y, labels[i], cMuted, "", ANCHOR_LEFT_UPPER);

         for(int c = 0; c < 3; c++)
           {
            Sim    sim = s.sim[f * 3 + c];
            int    n   = sim.wins + sim.losses;
            double avg = n > 0 ? sim.netR / n : 0.0;
            string value;
            color  clr = cText;

            if(i == 0)
               value = IntegerToString(n);
            else
               if(i == 1)
                 {
                  value = Percent(sim.wins, n);
                  if(n > 0)
                     clr = (100.0 * sim.wins / n >= breakEven) ? cUp : cDown;
                 }
               else
                 {
                  double v = (i == 2) ? sim.netR : avg;
                  value = (v > 0 ? "+" : "") + DoubleToString(v, i == 2 ? 1 : 3);
                  if(v != 0)
                     clr = v > 0 ? cUp : cDown;
                 }

            PanelText("C" + id + IntegerToString(c), xCol[c], y, value, clr,
                      "Menang " + IntegerToString(sim.wins) + " / kalah " +
                      IntegerToString(sim.losses), ANCHOR_RIGHT_UPPER, i == 2);
           }
        }
      y += rowH;
     }

   PanelText("FOOT", xLabel, y,
             "RR " + DoubleToString(InpRR, 1) + "  |  impas " +
             DoubleToString(breakEven, 1) + "%",
             cMuted, "1 R = risiko satu posisi", ANCHOR_LEFT_UPPER);
   y += rowH;
   PanelText("SIGNAL", xLabel, y, signal,
             signalDir > 0 ? cUp : signalDir < 0 ? cDown : cMuted,
             "Pola pada candle terakhir yang sudah close",
             ANCHOR_LEFT_UPPER, true);
  }

//+------------------------------------------------------------------+
//| Catat perbandingan ke tab Experts                                |
//+------------------------------------------------------------------+
void LogSummary(const Stats &s, const int bars)
  {
   string names[3] = {"STOP", "LIMIT50", "LIMIT61.8"};
   for(int i = 0; i < 6; i++)
     {
      Sim sim = s.sim[i];
      int n   = sim.wins + sim.losses;
      PrintFormat("BOP %s %s bars=%d spread=%d %s %s trade=%d winrate=%.1f netR=%.1f",
                  _Symbol, EnumToString(_Period), bars, InpSpreadPts,
                  i < 3 ? "tanpaFilter" :
                  InpFilterMode == BOP_FILTER_PATTERN ? "pola" :
                  "ema" + IntegerToString(InpEmaPeriod),
                  names[i % 3], n, n > 0 ? 100.0 * sim.wins / n : 0.0, sim.netR);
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
void RenderPanel()
  {
   if(InpPanelCompact)
     {
      int base = g_green ? 0 : 2;
      DrawCompactPanel(Pct(g_stats, 0, base), Pct(g_stats, 0, base + 1),
                       g_signal, g_pattern);
     }
   else
      DrawPanel(g_stats, InpFilterMode == BOP_FILTER_PATTERN ? g_signal : " ",
                g_pattern);
  }

//+------------------------------------------------------------------+
//| Posisi panel mengikuti ukuran chart, tanpa menunggu tick         |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam,
                  const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE && g_panelReady)
     {
      RenderPanel();
      ChartRedraw();
     }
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
   if(start < last)
     {
      // ema[j] = EMA candle ke-(start - 1 + j)
      double ema[];
      int count = last - start + 1;
      if(BarsCalculated(g_emaHandle) < rates_total ||
         CopyBuffer(g_emaHandle, 0, 1, count, ema) != count)
         return(prev_calculated);   // data EMA belum siap, coba di tick berikutnya

      for(int i = start; i < last; i++)
         ProcessBar(g_stats, i, open, high, low, close, spread, ema[i - start]);
      if(prev_calculated == 0)
         LogSummary(g_stats, last - first);
     }
   g_lastClosed = time[last - 1];

//--- level dan jaraknya tetap selama candle berjalan
   bool   green = close[last - 1] > open[last - 1];
   double step  = close[last - 1] * (InpPerc / 100.0);
   int    back  = (int)MathMax(1, MathMin(last, InpLineBars));

   int shown = DrawLevels(g_stats, green, time[last - back], time[last],
                          high[last - 1], low[last - 1], step);

   if(InpShowPanel)
     {
      string name;
      g_green   = green;
      g_pattern = PatternDir(last - 1, open, high, low, close, name);
      g_signal  = g_pattern > 0 ? "Sinyal: BUY (" + name + ")" :
                  g_pattern < 0 ? "Sinyal: SELL (" + name + ")" :
                  "Sinyal: NO TRADE (" + name + ")";
      g_panelReady = true;
      RenderPanel();
     }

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
