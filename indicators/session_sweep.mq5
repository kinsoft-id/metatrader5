//+------------------------------------------------------------------+
//|                                              session_sweep.mq5   |
//|  Konversi MQL5 dari Pine Script "Session Sweeps [LuxAlgo]"       |
//|  Karya asli: © LuxAlgo                                           |
//|  Lisensi: CC BY-NC-SA 4.0 (non-komersial)                        |
//|  https://creativecommons.org/licenses/by-nc-sa/4.0/              |
//+------------------------------------------------------------------+
#property copyright "Original © LuxAlgo - CC BY-NC-SA 4.0"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.00"
#property indicator_chart_window
#property indicator_plots 0

#define PREFIX    "SSW_"
#define SES_TOTAL 4
#define ATR_SWEEP 21
#define ATR_FVG   144

enum ENUM_DST_MODE   { DST_OFF, DST_ON, DST_AUTO };                  // Off / On / Otomatis
enum ENUM_BROKER_DST { BDST_AUTO, BDST_NONE, BDST_US, BDST_EU };     // Otomatis / Tanpa / US / Eropa
enum ENUM_TAB_POS    { POS_TL, POS_TC, POS_TR, POS_MR, POS_BL, POS_BC };
enum ENUM_TAB_SIZE   { TAB_TINY = 7, TAB_SMALL = 8, TAB_NORMAL = 10 };

input group "Waktu Server Broker"
input bool            InpAutoGMT   = true;      // Deteksi GMT offset otomatis
input double          InpGMTOffset = 2.0;       // GMT offset standar/winter (jika manual)
input ENUM_BROKER_DST InpBrokerDST = BDST_AUTO; // Aturan DST server broker

input group "Session Sweeps"
input bool   InpBuyZone     = true;        // Buyside Sweep Zones
input color  InpBuyColor    = C'255,152,0';// Warna Buyside
input double InpBuyMargin   = 1.3;         // Margin Buyside (x ATR)
input bool   InpSellZone    = true;        // Sellside Sweep Zones
input color  InpSellColor   = C'41,98,255';// Warna Sellside
input double InpSellMargin  = 1.3;         // Margin Sellside (x ATR)
input int    InpMarginLen   = 5;           // Sweep Margin Length
input bool   InpOncePerSes  = false;       // Deteksi sweep sekali per sesi
input bool   InpHideFake    = false;       // Sembunyikan zona sweep palsu
input color  InpFakeColor   = C'120,123,134'; // Warna zona sweep palsu
input int    InpZoneTransp  = 50;          // Transparansi zona (0-100)

input group "Sesi Asia"
input bool   InpAsShow  = true;             // Tampilkan
input string InpAsName  = "Asia";           // Nama
input int    InpAsStart = 9;                // Jam mulai (Tokyo)
input int    InpAsEnd   = 18;               // Jam selesai
input color  InpAsColor = C'255,235,59';    // Warna
input bool   InpAsMM    = true;             // Extend Max/Min
input bool   InpAsMid   = false;            // Extend Mid
input bool   InpAsFill  = true;             // Fill

input group "Sesi London"
input bool   InpLdShow  = true;             // Tampilkan
input string InpLdName  = "London";         // Nama
input int    InpLdStart = 8;                // Jam mulai (London)
input int    InpLdEnd   = 17;               // Jam selesai
input color  InpLdColor = C'41,98,255';     // Warna
input bool   InpLdMM    = true;             // Extend Max/Min
input bool   InpLdMid   = false;            // Extend Mid
input bool   InpLdFill  = true;             // Fill

input group "Sesi NY AM"
input bool   InpNaShow  = true;             // Tampilkan
input string InpNaName  = "NY AM";          // Nama
input int    InpNaStart = 8;                // Jam mulai (New York)
input int    InpNaEnd   = 13;               // Jam selesai
input color  InpNaColor = C'255,152,0';     // Warna
input bool   InpNaMM    = true;             // Extend Max/Min
input bool   InpNaMid   = false;            // Extend Mid
input bool   InpNaFill  = true;             // Fill

input group "Sesi NY PM"
input bool   InpNpShow  = true;             // Tampilkan
input string InpNpName  = "NY PM";          // Nama
input int    InpNpStart = 13;               // Jam mulai (New York)
input int    InpNpEnd   = 19;               // Jam selesai
input color  InpNpColor = C'242,54,69';     // Warna
input bool   InpNpMM    = true;             // Extend Max/Min
input bool   InpNpMid   = false;            // Extend Mid
input bool   InpNpFill  = true;             // Fill

input group "Sesi - Umum"
input ENUM_DST_MODE InpNyDST    = DST_AUTO; // DST New York
input ENUM_DST_MODE InpLdnDST   = DST_AUTO; // DST London
input bool          InpExtLines = true;     // Garis High/Low sesi
input bool          InpSesNames = true;     // Nama sesi
input int           InpLineW    = 1;        // Lebar garis sesi
input int           InpFillTr   = 90;       // Transparansi fill sesi (0-100)

input group "Market Structure Shifts"
input bool   InpMSS      = false;           // Market Structure Shifts
input int    InpMSSLen   = 8;               // Detection Length
input color  InpMSSBull  = C'8,153,129';    // Bullish
input color  InpMSSBear  = C'242,54,69';    // Bearish

input group "Fair Value Gaps"
input bool   InpFVG       = false;          // Fair Value Gaps
input double InpFVGWidth  = 1.0;            // Filter lebar FVG (x ATR 144)
input color  InpFVGBull   = C'8,153,129';   // Bullish Imbalance
input color  InpFVGBear   = C'242,54,69';   // Bearish Imbalance
input int    InpFVGTransp = 80;             // Transparansi FVG (0-100)

input group "Tabel Sesi"
input bool          InpTable     = true;      // Tampilkan tabel sesi
input bool          InpHideNonFx = false;     // Sembunyikan jika bukan Forex/CFD
input ENUM_TAB_SIZE InpTabSize   = TAB_SMALL; // Ukuran teks
input ENUM_TAB_POS  InpTabPos    = POS_TR;    // Posisi

input group "Lainnya"
input int    InpHistoryBars = 5000;         // Jumlah candle historis (0 = semua)
input bool   InpAlerts      = false;        // Alert saat level sesi ditembus

//--- konfigurasi sesi (0 = Asia, 1 = London, 2 = NY AM, 3 = NY PM)
struct SesCfg
  {
   bool   show;
   string name;
   int    start;
   int    end;
   color  clr;
   bool   mm;
   bool   mid;
   bool   fill;
  };

//--- kotak sesi yang sedang berjalan
struct Range
  {
   bool     has;
   long     id;
   int      x1, x2;
   double   hi, lo;
  };

//--- garis high/mid/low hasil perpanjangan sesi yang sudah selesai
struct Level
  {
   bool     has;
   long     id;
   int      x1, x2;
   double   hi, lo;
   int      ses;
  };

//--- zona sweep / FVG beserta status deteksinya
struct Zone
  {
   bool     has;       // ada objek
   bool     active;    // zona masih dipantau   (bzB / szB)
   bool     swept;     // level sudah ditembus  (bsB / ssB)
   long     id;
   int      x1, x2;
   double   top, bot;
   color    clr;
  };

struct State
  {
   Range    cur[SES_TOTAL];
   bool     wasActive[SES_TOTAL];
   Level    prev;              // level sesi terakhir
   Level    lon;               // level London yang ditahan sampai NY PM selesai
   double   fsHigh, fsLow;
   Zone     buy, sell, lbuy, lsell;
   Zone     fvg;
   bool     fvgBull;
   // ATR (RMA seperti ta.atr)
   int      atrCount;
   double   sum21, atr21, sum144, atr144;
   // Market structure
   double   ph, pl;
   int      pht, plt;
   bool     phx, plx;
   int      shift;
  };

SesCfg   g_cfg[SES_TOTAL];
State    g_state;            // hanya berisi candle yang sudah close
int      g_next   = -1;      // index candle close berikutnya yang akan diproses
int      g_total  = 0;
datetime g_lastTime = 0;     // waktu candle terakhir (untuk ekstrapolasi)
double   g_stdOffset = 0;    // GMT offset standar server (jam)
int      g_brokerDst = BDST_NONE;
bool     g_tfOk = false;
datetime g_alerted[4];

//+------------------------------------------------------------------+
//| Helper waktu                                                     |
//+------------------------------------------------------------------+
datetime NthSunday(const int year, const int month, const int nth)
  {
   MqlDateTime d;
   datetime first = StringToTime(StringFormat("%d.%02d.01", year, month));
   TimeToStruct(first, d);
   int day = 1 + (7 - d.day_of_week) % 7 + (nth - 1) * 7;
   return(first + (day - 1) * 86400);
  }

datetime LastSunday(const int year, const int month)
  {
   MqlDateTime d;
   datetime last = StringToTime(StringFormat("%d.%02d.31", year, month)); // Maret & Oktober = 31 hari
   TimeToStruct(last, d);
   return(last - d.day_of_week * 86400);
  }

bool IsDstUS(const datetime t)
  {
   MqlDateTime d;
   TimeToStruct(t, d);
   return(t >= NthSunday(d.year, 3, 2) && t < NthSunday(d.year, 11, 1));
  }

bool IsDstEU(const datetime t)
  {
   MqlDateTime d;
   TimeToStruct(t, d);
   return(t >= LastSunday(d.year, 3) && t < LastSunday(d.year, 10));
  }

int BrokerDstShift(const datetime t)
  {
   if(g_brokerDst == BDST_US) return(IsDstUS(t) ? 1 : 0);
   if(g_brokerDst == BDST_EU) return(IsDstEU(t) ? 1 : 0);
   return(0);
  }

datetime ToUTC(const datetime server)
  {
   return(server - (int)((g_stdOffset + BrokerDstShift(server)) * 3600));
  }

void DetectOffset()
  {
   g_brokerDst = InpBrokerDST;
   double current = 0;
   bool   detected = false;

   if(InpAutoGMT && !MQLInfoInteger(MQL_TESTER) && TimeTradeServer() > 0)
     {
      current  = MathRound((double)(TimeTradeServer() - TimeGMT()) / 1800.0) / 2.0;
      detected = true;
     }

   if(InpBrokerDST == BDST_AUTO)
     {
      // server GMT+2/+3 umumnya mengikuti DST Amerika (candle harian tutup jam 5 sore NY)
      double probe = detected ? current : InpGMTOffset;
      g_brokerDst = (probe == 2.0 || probe == 3.0) ? BDST_US : BDST_NONE;
     }

   g_stdOffset = InpGMTOffset;
   if(detected)
     {
      g_stdOffset = current;
      g_stdOffset -= BrokerDstShift(TimeTradeServer());
     }

   PrintFormat("Session Sweeps: GMT offset standar server = %.1f, DST broker = %s",
               g_stdOffset, EnumToString((ENUM_BROKER_DST)g_brokerDst));
  }

//--- selisih jam zona waktu sesi terhadap UTC
int SessionOffset(const int ses, const datetime utc)
  {
   if(ses == 0)
      return(9);
   ENUM_DST_MODE mode = (ses == 1) ? InpLdnDST : InpNyDST;
   int dst = 0;
   if(mode == DST_ON)
      dst = 1;
   else if(mode == DST_AUTO)
      dst = (ses == 1 ? IsDstEU(utc) : IsDstUS(utc)) ? 1 : 0;
   return((ses == 1 ? 0 : -5) + dst);
  }

bool InSession(const int ses, const datetime server)
  {
   datetime utc = ToUTC(server);
   long local = (long)utc + SessionOffset(ses, utc) * 3600;
   int h = (int)((local / 3600) % 24);
   return(h >= g_cfg[ses].start && h < g_cfg[ses].end);
  }

datetime TimeOfIndex(const int idx, const datetime &time[])
  {
   if(idx < g_total)
      return(time[MathMax(idx, 0)]);
   return(g_lastTime + (datetime)((idx - g_total + 1) * PeriodSeconds()));
  }

//+------------------------------------------------------------------+
//| Helper gambar                                                    |
//+------------------------------------------------------------------+
// MT5 tidak punya warna transparan: campur dengan warna background chart
color Blend(const color c, const int transp)
  {
   color bg = (color)ChartGetInteger(0, CHART_COLOR_BACKGROUND);
   double a = 1.0 - MathMax(0, MathMin(100, transp)) / 100.0;
   int r = (int)MathRound((c & 0xFF) * a + (bg & 0xFF) * (1 - a));
   int g = (int)MathRound(((c >> 8) & 0xFF) * a + ((bg >> 8) & 0xFF) * (1 - a));
   int b = (int)MathRound(((c >> 16) & 0xFF) * a + ((bg >> 16) & 0xFF) * (1 - a));
   return((color)(r | (g << 8) | (b << 16)));
  }

void SetCommon(const string name)
  {
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
  }

void PutLine(const string name, const datetime t1, const datetime t2, const double price,
             const color clr, const ENUM_LINE_STYLE style, const int width)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TREND, 0, t1, price, t2, price);
      ObjectSetInteger(0, name, OBJPROP_RAY_RIGHT, false);
      SetCommon(name);
     }
   ObjectMove(0, name, 0, t1, price);
   ObjectMove(0, name, 1, t2, price);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_STYLE, style);
   ObjectSetInteger(0, name, OBJPROP_WIDTH, width);
  }

void PutRect(const string name, const datetime t1, const double p1,
             const datetime t2, const double p2, const color clr)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_RECTANGLE, 0, t1, p1, t2, p2);
      ObjectSetInteger(0, name, OBJPROP_FILL, true);
      ObjectSetInteger(0, name, OBJPROP_BACK, true);
      SetCommon(name);
     }
   ObjectMove(0, name, 0, t1, p1);
   ObjectMove(0, name, 1, t2, p2);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
  }

void PutText(const string name, const datetime t, const double price, const string text,
             const color clr, const ENUM_ANCHOR_POINT anchor)
  {
   if(ObjectFind(0, name) < 0)
     {
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
      ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 7);
      SetCommon(name);
     }
   ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
  }

void DrawRange(const Range &r, const int ses, const datetime &time[])
  {
   if(!r.has)
      return;
   string   id = PREFIX + "S" + IntegerToString(ses) + "_" + IntegerToString(r.id);
   datetime t1 = TimeOfIndex(r.x1, time), t2 = TimeOfIndex(r.x2, time);
   color    line = InpExtLines ? g_cfg[ses].clr : Blend(g_cfg[ses].clr, InpFillTr);

   if(g_cfg[ses].fill)
      PutRect(id + "_F", t1, r.hi, t2, r.lo, Blend(g_cfg[ses].clr, InpFillTr));
   PutLine(id + "_H", t1, t2, r.hi, line, STYLE_SOLID, InpLineW);
   PutLine(id + "_L", t1, t2, r.lo, line, STYLE_SOLID, InpLineW);
   if(InpSesNames)
      PutText(id + "_N", t1, r.lo, g_cfg[ses].name, Blend(g_cfg[ses].clr, 25), ANCHOR_LEFT_UPPER);
  }

void DrawLevel(const Level &l, const string kind, const datetime &time[])
  {
   if(!l.has)
      return;
   string   id = PREFIX + kind + IntegerToString(l.ses) + "_" + IntegerToString(l.id);
   datetime t1 = TimeOfIndex(l.x1, time), t2 = TimeOfIndex(l.x2, time);

   if(g_cfg[l.ses].mm)
     {
      PutLine(id + "_H", t1, t2, l.hi, g_cfg[l.ses].clr, STYLE_DOT, 1);
      PutLine(id + "_L", t1, t2, l.lo, g_cfg[l.ses].clr, STYLE_DOT, 1);
     }
   if(g_cfg[l.ses].mid)
      PutLine(id + "_M", t1, t2, (l.hi + l.lo) / 2.0, g_cfg[l.ses].clr, STYLE_DOT, 1);
  }

void DrawZone(const Zone &z, const string kind, const datetime &time[])
  {
   if(!z.has)
      return;
   string name = PREFIX + kind + IntegerToString(z.id);
   if(z.clr == clrNONE)
      ObjectDelete(0, name);
   else
      PutRect(name, TimeOfIndex(z.x1, time), z.top, TimeOfIndex(z.x2, time), z.bot, z.clr);
  }

void Render(const State &s, const datetime &time[])
  {
   for(int k = 0; k < SES_TOTAL; k++)
      DrawRange(s.cur[k], k, time);
   DrawLevel(s.prev, "P", time);
   DrawLevel(s.lon, "K", time);
   DrawZone(s.buy, "BZ_", time);
   DrawZone(s.sell, "SZ_", time);
   DrawZone(s.lbuy, "LBZ_", time);
   DrawZone(s.lsell, "LSZ_", time);
   DrawZone(s.fvg, "FVG_", time);
  }

//+------------------------------------------------------------------+
//| Sesi                                                             |
//+------------------------------------------------------------------+
void StepSession(State &s, const int k, const int i, const datetime &time[],
                 const double &high[], const double &low[])
  {
   if(!g_cfg[k].show)
      return;

   bool active = InSession(k, time[i]);
   bool was    = s.wasActive[k];
   s.wasActive[k] = active;

   if(active && !was)
     {
      DrawRange(s.cur[k], k, time);   // finalkan sesi sebelumnya
      s.cur[k].has = true;
      s.cur[k].id  = (long)time[i];
      s.cur[k].x1  = i;
      s.cur[k].hi  = high[i];
      s.cur[k].lo  = low[i];
     }

   if(active && s.cur[k].has)
     {
      s.cur[k].hi = MathMax(s.cur[k].hi, high[i]);
      s.cur[k].lo = MathMin(s.cur[k].lo, low[i]);
      s.cur[k].x2 = i;
     }

   if(!active && was && s.cur[k].has)
     {
      DrawLevel(s.prev, "P", time);
      s.prev.has = true;
      s.prev.id  = (long)time[i];
      s.prev.x1  = i - 1;
      s.prev.x2  = i;
      s.prev.hi  = s.cur[k].hi;
      s.prev.lo  = s.cur[k].lo;
      s.prev.ses = k;

      s.buy.swept  = false;
      s.buy.active = false;
      s.sell.swept  = false;
      s.sell.active = false;

      if(k == 1 && g_cfg[2].show)
        {
         s.fsHigh = s.cur[k].hi;
         s.fsLow  = s.cur[k].lo;
         DrawLevel(s.lon, "K", time);
         s.lon = s.prev;
         s.lbuy.swept   = false;
         s.lbuy.active  = false;
         s.lsell.swept  = false;
         s.lsell.active = false;
        }
      else if(k == 3)
        {
         s.fsHigh = DBL_MAX;   // level London dinonaktifkan
         s.fsLow  = 0;
        }
     }

   if(!active)
     {
      if(s.prev.has)
         s.prev.x2 = i - 1;
      if(k == 1 && s.fsLow != 0 && s.lon.has)
         s.lon.x2 = i - 1;
     }
  }

//+------------------------------------------------------------------+
//| Sweep                                                            |
//+------------------------------------------------------------------+
void SweepAlert(const int kind, const datetime bar, const bool buy, const double price)
  {
   if(!InpAlerts || g_alerted[kind] == bar)
      return;
   g_alerted[kind] = bar;
   Alert(_Symbol, " ", buy ? "buyside" : "sellside", " session level breached, price ",
         DoubleToString(price, _Digits), ", timeframe ", StringSubstr(EnumToString(_Period), 7));
  }

//--- buyside (buy = true) atau sellside; logika sellside = cermin buyside
void StepSweep(Zone &z, const bool buy, const double level, const bool isLondon,
               const int i, const double atr, const datetime &time[],
               const double o, const double h, const double l, const double c,
               const bool live)
  {
   double margin = (buy ? InpBuyMargin : InpSellMargin) * atr;
   string kind   = isLondon ? (buy ? "LBZ_" : "LSZ_") : (buy ? "BZ_" : "SZ_");
   color  fake   = InpHideFake ? clrNONE : Blend(InpFakeColor, 73);

   if(!z.swept)
     {
      bool breach = buy ? (h > level && o < level) : (l < level && o > level);
      if(!breach)
         return;

      if(live)
         SweepAlert((buy ? 0 : 2) + (isLondon ? 1 : 0), time[i], buy, c);

      DrawZone(z, kind, time);        // finalkan zona sebelumnya
      z.has    = true;
      z.active = true;
      z.swept  = true;
      z.id     = (long)time[i];
      z.x1     = i - 1;
      z.x2     = i + 1;
      z.top    = buy ? MathMin(level + margin, h) : level;
      z.bot    = buy ? level : MathMax(level - margin, l);
      z.clr    = Blend(buy ? InpBuyColor : InpSellColor, InpZoneTransp);
     }
   else if(z.active)
     {
      if(l > level - margin && h < level + margin)
        {
         if(buy)
            z.top = MathMax(h, z.top);
         else
            z.bot = MathMin(l, z.bot);

         if(buy ? h > level : l < level)
            z.x2 = i + 1;
        }
      else if(buy ? c > level + margin * 1.5 : c < level - margin * 1.5)
        {
         z.clr = fake;
         z.x2  = (buy || isLondon) ? i : i + 1;
         z.active = false;
        }
      else if(i - z.x2 >= InpMarginLen)
        {
         if(buy ? h > level + margin : l < level - margin)
           {
            z.clr = fake;
            z.x2  = i + 1;
           }
         z.active = false;
         if(!InpOncePerSes)
            z.swept = false;
        }
     }
  }

//+------------------------------------------------------------------+
//| Market Structure Shifts                                          |
//+------------------------------------------------------------------+
void DrawShift(const string id, const datetime t1, const datetime t2, const double price,
               const color clr, const bool bull)
  {
   PutLine(id + "_L", t1, t2, price, clr, STYLE_SOLID, 1);
   PutText(id + "_T", t1, price, "CHoCH", clr, bull ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
  }

void StepStructure(State &s, const int i, const datetime &time[],
                   const double &high[], const double &low[], const double &close[])
  {
   int p = i - InpMSSLen;
   if(p - InpMSSLen >= 0)
     {
      bool isHigh = true, isLow = true;
      for(int k = 1; k <= InpMSSLen; k++)
        {
         if(high[p - k] > high[p] || high[p + k] >= high[p]) isHigh = false;
         if(low[p - k]  < low[p]  || low[p + k]  <= low[p])  isLow  = false;
        }
      if(isHigh) { s.ph = high[p]; s.pht = p; s.phx = false; }
      if(isLow)  { s.pl = low[p];  s.plt = p; s.plx = false; }
     }

   string id = PREFIX + "MSS_" + IntegerToString((long)time[i]);

   if(s.ph > 0 && !s.phx && close[i] > s.ph)
     {
      s.phx = true;
      if(s.shift == -1)
         DrawShift(id + "B", time[s.pht], time[i], s.ph, InpMSSBull, true);
      s.shift = 1;
     }

   if(s.pl > 0 && !s.plx && close[i] < s.pl)
     {
      s.plx = true;
      if(s.shift == 1)
         DrawShift(id + "S", time[s.plt], time[i], s.pl, InpMSSBear, false);
      s.shift = -1;
     }
  }

//+------------------------------------------------------------------+
//| Fair Value Gaps                                                  |
//+------------------------------------------------------------------+
void StepFVG(State &s, const int i, const double atr, const datetime &time[],
             const double &high[], const double &low[], const double &close[])
  {
   if(i < 3)
      return;

   bool bullG  = low[i] > high[i - 1];
   bool bearG  = high[i] < low[i - 1];
   bool bullG1 = low[i - 1] > high[i - 2];
   bool bearG1 = high[i - 1] < low[i - 2];

   bool bull = (low[i] - high[i - 2]) > atr && low[i] > high[i - 2] &&
               close[i - 1] > high[i - 2] && !(bullG || bullG1);
   bool bear = (low[i - 2] - high[i]) > atr && high[i] < low[i - 2] &&
               close[i - 1] < low[i - 2] && !(bearG || bearG1);

   if(bull || bear)
     {
      DrawZone(s.fvg, "FVG_", time);   // gap lama tetap tampil, berhenti diperpanjang
      s.fvg.has    = true;
      s.fvg.active = true;
      s.fvg.id     = (long)time[i];
      s.fvg.x1     = i - 1;
      s.fvg.x2     = i;
      s.fvg.top    = bull ? low[i] : low[i - 2];
      s.fvg.bot    = bull ? high[i - 2] : high[i];
      s.fvg.clr    = Blend(bull ? InpFVGBull : InpFVGBear, InpFVGTransp);
      s.fvgBull    = bull;
     }

   if(bullG || bearG)
      s.fvg.active = false;

   if(s.fvg.active)
     {
      if(high[i] > s.fvg.bot && low[i] < s.fvg.top)
        {
         if(s.fvgBull ? low[i] <= s.fvg.bot : high[i] >= s.fvg.top)
            s.fvg.active = false;
        }
      s.fvg.x2 = i;
     }
  }

//+------------------------------------------------------------------+
//| Proses satu candle                                               |
//+------------------------------------------------------------------+
double Rma(double &sum, const double prev, const int count, const int len, const double tr)
  {
   if(count <= len)
     {
      sum += tr;
      return(count == len ? sum / len : 0);
     }
   return((prev * (len - 1) + tr) / len);
  }

void Step(State &s, const int i, const datetime &time[], const double &open[],
          const double &high[], const double &low[], const double &close[], const bool live)
  {
   double tr = high[i] - low[i];
   if(i > 0)
      tr = MathMax(tr, MathMax(MathAbs(high[i] - close[i - 1]), MathAbs(low[i] - close[i - 1])));
   s.atrCount++;
   s.atr21  = Rma(s.sum21, s.atr21, s.atrCount, ATR_SWEEP, tr);
   s.atr144 = Rma(s.sum144, s.atr144, s.atrCount, ATR_FVG, tr);

   if(g_tfOk)
     {
      for(int k = 0; k < SES_TOTAL; k++)
         StepSession(s, k, i, time, high, low);

      if(s.atr21 > 0)
        {
         bool london = g_cfg[1].show && g_cfg[2].show && s.lon.has;
         if(InpBuyZone)
           {
            if(s.prev.has)
               StepSweep(s.buy, true, s.prev.hi, false, i, s.atr21, time,
                         open[i], high[i], low[i], close[i], live);
            if(london)
               StepSweep(s.lbuy, true, s.fsHigh, true, i, s.atr21, time,
                         open[i], high[i], low[i], close[i], live);
           }
         if(InpSellZone)
           {
            if(s.prev.has)
               StepSweep(s.sell, false, s.prev.lo, false, i, s.atr21, time,
                         open[i], high[i], low[i], close[i], live);
            if(london)
               StepSweep(s.lsell, false, s.fsLow, true, i, s.atr21, time,
                         open[i], high[i], low[i], close[i], live);
           }
        }
     }

   if(InpMSS)
      StepStructure(s, i, time, high, low, close);

   if(InpFVG)
      StepFVG(s, i, s.atr144 * InpFVGWidth, time, high, low, close);
  }

//+------------------------------------------------------------------+
//| Tabel sesi                                                       |
//+------------------------------------------------------------------+
string SessionStatus(const int k, bool &open)
  {
   datetime utc   = TimeGMT();
   datetime local = utc + SessionOffset(k, utc) * 3600;
   MqlDateTime d;
   TimeToStruct(local, d);

   string stamp = StringFormat("%02d/%02d/%d-%02d:%02d:%02d", d.day, d.mon, d.year, d.hour, d.min, d.sec);
   int now   = d.hour * 3600 + d.min * 60 + d.sec;
   int start = g_cfg[k].start * 3600;
   int end   = g_cfg[k].end * 3600;
   open = false;

   if(d.day_of_week == 0 || d.day_of_week == 6 || (d.day_of_week == 5 && now >= end))
      return(stamp + "  Weekend");

   open = (now >= start && now < end);
   int left = open ? end - now : (start - now + 86400) % 86400;
   return(stamp + (open ? "  Closes in " : "  Opens in ") +
          StringFormat("%02d:%02d:%02d", left / 3600, left / 60 % 60, left % 60));
  }

void PutCell(const string name, const int x, const int y, const int w, const int h,
             const string text, const color clr, const color bg)
  {
   string box = name + "_B", lbl = name + "_T";
   if(ObjectFind(0, box) < 0)
     {
      ObjectCreate(0, box, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, box, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, box, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      SetCommon(box);
      ObjectCreate(0, lbl, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, lbl, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetString(0, lbl, OBJPROP_FONT, "Consolas");
      SetCommon(lbl);
     }
   ObjectSetInteger(0, box, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, box, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, box, OBJPROP_XSIZE, w);
   ObjectSetInteger(0, box, OBJPROP_YSIZE, h);
   ObjectSetInteger(0, box, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, box, OBJPROP_COLOR, bg);
   ObjectSetInteger(0, lbl, OBJPROP_XDISTANCE, x + 4);
   ObjectSetInteger(0, lbl, OBJPROP_YDISTANCE, y + 2);
   ObjectSetInteger(0, lbl, OBJPROP_FONTSIZE, InpTabSize);
   ObjectSetInteger(0, lbl, OBJPROP_COLOR, clr);
   ObjectSetString(0, lbl, OBJPROP_TEXT, text);
  }

void DrawTable()
  {
   if(!InpTable)
      return;
   long mode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_CALC_MODE);
   if(InpHideNonFx && mode != SYMBOL_CALC_MODE_FOREX && mode != SYMBOL_CALC_MODE_FOREX_NO_LEVERAGE &&
      mode != SYMBOL_CALC_MODE_CFD && mode != SYMBOL_CALC_MODE_CFDLEVERAGE && mode != SYMBOL_CALC_MODE_CFDINDEX)
      return;

   string status[SES_TOTAL];
   bool   open[SES_TOTAL];
   uint   nameW = 0, statW = 0, textH = 0, w, h;
   TextSetFont("Consolas", -(int)InpTabSize * 10);

   for(int k = 0; k < SES_TOTAL; k++)
     {
      status[k] = SessionStatus(k, open[k]);
      TextGetSize(g_cfg[k].name, w, h);
      nameW = MathMax(nameW, w);
      TextGetSize(status[k], w, h);
      statW = MathMax(statW, w);
      textH = MathMax(textH, h);
     }

   int colA = 10, colB = (int)nameW + 12, colC = (int)statW + 12;
   int rowH = (int)textH + 5, gap = 3;
   int width = colA + colB + colC + 2 * gap;
   int height = SES_TOTAL * (rowH + gap);
   int cw = (int)ChartGetInteger(0, CHART_WIDTH_IN_PIXELS);
   int ch = (int)ChartGetInteger(0, CHART_HEIGHT_IN_PIXELS);

   int x = 10, y = 20;
   if(InpTabPos == POS_TC || InpTabPos == POS_BC) x = (cw - width) / 2;
   if(InpTabPos == POS_TR || InpTabPos == POS_MR) x = cw - width - 10;
   if(InpTabPos == POS_MR) y = (ch - height) / 2;
   if(InpTabPos == POS_BL || InpTabPos == POS_BC) y = ch - height - 10;

   for(int k = 0; k < SES_TOTAL; k++)
     {
      string id   = PREFIX + "TAB" + IntegerToString(k);
      int    top  = y + k * (rowH + gap);
      color  sesC = open[k] ? C'38,166,154' : C'239,83,80';
      PutCell(id + "a", x, top, colA, rowH, "", g_cfg[k].clr, g_cfg[k].clr);
      PutCell(id + "b", x + colA + gap, top, colB, rowH, g_cfg[k].name, g_cfg[k].clr, Blend(g_cfg[k].clr, 75));
      PutCell(id + "c", x + colA + colB + 2 * gap, top, colC, rowH, status[k], sesC, Blend(sesC, 75));
     }
  }

//+------------------------------------------------------------------+
void SetCfg(const int k, const bool show, const string name, const int start, const int end,
            const color clr, const bool mm, const bool mid, const bool fill)
  {
   g_cfg[k].show  = show;
   g_cfg[k].name  = name;
   g_cfg[k].start = start;
   g_cfg[k].end   = end;
   g_cfg[k].clr   = clr;
   g_cfg[k].mm    = mm;
   g_cfg[k].mid   = mid;
   g_cfg[k].fill  = fill;
  }

int OnInit()
  {
   if(InpMarginLen < 1 || InpMSSLen < 1)
      return(INIT_PARAMETERS_INCORRECT);

   SetCfg(0, InpAsShow, InpAsName, InpAsStart, InpAsEnd, InpAsColor, InpAsMM, InpAsMid, InpAsFill);
   SetCfg(1, InpLdShow, InpLdName, InpLdStart, InpLdEnd, InpLdColor, InpLdMM, InpLdMid, InpLdFill);
   SetCfg(2, InpNaShow, InpNaName, InpNaStart, InpNaEnd, InpNaColor, InpNaMM, InpNaMid, InpNaFill);
   SetCfg(3, InpNpShow, InpNpName, InpNpStart, InpNpEnd, InpNpColor, InpNpMM, InpNpMid, InpNpFill);

   g_tfOk = (PeriodSeconds() <= 300);
   g_next = -1;
   ArrayInitialize(g_alerted, 0);

   IndicatorSetString(INDICATOR_SHORTNAME, "Session Sweeps [LuxAlgo]");
   if(!g_tfOk)
     {
      string note = PREFIX + "NOTE";
      ObjectCreate(0, note, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, note, OBJPROP_CORNER, CORNER_RIGHT_LOWER);
      ObjectSetInteger(0, note, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
      ObjectSetInteger(0, note, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, note, OBJPROP_YDISTANCE, 10);
      ObjectSetInteger(0, note, OBJPROP_COLOR, (color)ChartGetInteger(0, CHART_COLOR_FOREGROUND));
      ObjectSetString(0, note, OBJPROP_TEXT, "Session Sweeps hanya untuk timeframe M1 - M5");
     }
   EventSetTimer(1);
   return(INIT_SUCCEEDED);
  }

void OnDeinit(const int reason)
  {
   EventKillTimer();
   ObjectsDeleteAll(0, PREFIX);
   ChartRedraw();
  }

void OnTimer()
  {
   DrawTable();
   ChartRedraw();
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   if(id == CHARTEVENT_CHART_CHANGE)
     {
      DrawTable();
      ChartRedraw();
     }
  }

//--- hapus objek FVG/CHoCH milik satu candle (kondisinya bisa batal sebelum close)
void ClearBar(const datetime bar)
  {
   string tag = IntegerToString((long)bar);
   ObjectDelete(0, PREFIX + "FVG_" + tag);
   ObjectDelete(0, PREFIX + "MSS_" + tag + "B_L");
   ObjectDelete(0, PREFIX + "MSS_" + tag + "B_T");
   ObjectDelete(0, PREFIX + "MSS_" + tag + "S_L");
   ObjectDelete(0, PREFIX + "MSS_" + tag + "S_T");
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
      return(0);

   ArraySetAsSeries(time, false);
   ArraySetAsSeries(open, false);
   ArraySetAsSeries(high, false);
   ArraySetAsSeries(low, false);
   ArraySetAsSeries(close, false);

   g_total    = rates_total;
   g_lastTime = time[rates_total - 1];
   bool reset = (prev_calculated == 0 || g_next < 0 || g_next > rates_total - 1);

   if(reset)
     {
      ObjectsDeleteAll(0, PREFIX + "S");   // sesi & zona sellside
      ObjectsDeleteAll(0, PREFIX + "P");
      ObjectsDeleteAll(0, PREFIX + "K");
      ObjectsDeleteAll(0, PREFIX + "BZ_");
      ObjectsDeleteAll(0, PREFIX + "L");
      ObjectsDeleteAll(0, PREFIX + "FVG_");
      ObjectsDeleteAll(0, PREFIX + "MSS_");
      DetectOffset();

      ZeroMemory(g_state);
      g_state.fsHigh = DBL_MAX;

      g_next = 0;
      if(InpHistoryBars > 0 && rates_total > InpHistoryBars)
         g_next = rates_total - InpHistoryBars;

      // jangan mulai menggambar sesi yang terpotong di awal data
      for(int k = 0; k < SES_TOTAL; k++)
         g_state.wasActive[k] = InSession(k, time[g_next]);
     }

   //--- candle yang sudah close: simpan permanen
   for(; g_next < rates_total - 1 && !IsStopped(); g_next++)
     {
      if(!reset)
         ClearBar(time[g_next]);   // buang objek sementara dari saat candle masih berjalan
      Step(g_state, g_next, time, open, high, low, close, false);
     }

   //--- kembalikan gambar ke kondisi candle close terakhir
   Render(g_state, time);

   //--- candle berjalan: hitung pada salinan state (rollback seperti Pine)
   int    last = rates_total - 1;
   ClearBar(time[last]);

   State live = g_state;
   Step(live, last, time, open, high, low, close, prev_calculated > 0);
   Render(live, time);

   if(reset)
      DrawTable();

   ChartRedraw();
   return(rates_total);
  }
//+------------------------------------------------------------------+
