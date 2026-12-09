//+------------------------------------------------------------------+
//|                                             reversal_signals.mq5 |
//|  MQL5 port of "Reversal Signals [LuxAlgo]" (Pine Script v5)      |
//|                                                                  |
//|  Original work © LuxAlgo, licensed under CC BY-NC-SA 4.0         |
//|  https://creativecommons.org/licenses/by-nc-sa/4.0/              |
//|  This port is a derivative work under the same license.          |
//+------------------------------------------------------------------+
#property copyright "© LuxAlgo (original Pine Script), MQL5 port"
#property link      "https://creativecommons.org/licenses/by-nc-sa/4.0/"
#property version   "1.00"
#property description "Reversal Signals: Momentum Phase (9 count) & Trend Exhaustion Phase (13 count)"
#property indicator_chart_window
#property indicator_buffers 18
#property indicator_plots   18

//--- 0..1 : Support & Resistance levels
#property indicator_label1  "Resistance Levels"
#property indicator_type1   DRAW_LINE
#property indicator_color1  C'242,54,69'
#property indicator_width1  2
#property indicator_label2  "Support Levels"
#property indicator_type2   DRAW_LINE
#property indicator_color2  C'8,153,129'
#property indicator_width2  2
//--- 2..3 : diamonds on new S/R levels
#property indicator_label3  "Resistance Diamond"
#property indicator_type3   DRAW_ARROW
#property indicator_color3  C'242,54,69'
#property indicator_width3  1
#property indicator_label4  "Support Diamond"
#property indicator_type4   DRAW_ARROW
#property indicator_color4  C'8,153,129'
#property indicator_width4  1
//--- 4..5 : momentum risk levels
#property indicator_label5  "Bullish Momentum Risk Levels"
#property indicator_type5   DRAW_ARROW
#property indicator_color5  C'41,98,255'
#property indicator_width5  1
#property indicator_label6  "Bearish Momentum Risk Levels"
#property indicator_type6   DRAW_ARROW
#property indicator_color6  C'41,98,255'
#property indicator_width6  1
//--- 6..9 : exhaustion target / risk levels
#property indicator_label7  "Bullish Exhaustion Target Levels"
#property indicator_type7   DRAW_ARROW
#property indicator_color7  C'120,123,134'
#property indicator_width7  1
#property indicator_label8  "Bullish Exhaustion Risk Levels"
#property indicator_type8   DRAW_ARROW
#property indicator_color8  C'0,188,212'
#property indicator_width8  1
#property indicator_label9  "Bearish Exhaustion Risk Levels"
#property indicator_type9   DRAW_ARROW
#property indicator_color9  C'0,188,212'
#property indicator_width9  1
#property indicator_label10 "Bearish Exhaustion Target Levels"
#property indicator_type10  DRAW_ARROW
#property indicator_color10 C'120,123,134'
#property indicator_width10 1
//--- 10..15 : momentum phase signals
#property indicator_label11 "Bullish Momentum Phases"
#property indicator_type11  DRAW_ARROW
#property indicator_color11 C'8,153,129'
#property indicator_width11 2
#property indicator_label12 "Perfect Bullish Momentum Phases"
#property indicator_type12  DRAW_ARROW
#property indicator_color12 clrLime
#property indicator_width12 2
#property indicator_label13 "Early Bullish Momentum Phases"
#property indicator_type13  DRAW_ARROW
#property indicator_color13 C'8,153,129'
#property indicator_width13 1
#property indicator_label14 "Bearish Momentum Phases"
#property indicator_type14  DRAW_ARROW
#property indicator_color14 C'242,54,69'
#property indicator_width14 2
#property indicator_label15 "Perfect Bearish Momentum Phases"
#property indicator_type15  DRAW_ARROW
#property indicator_color15 clrMagenta
#property indicator_width15 2
#property indicator_label16 "Early Bearish Momentum Phases"
#property indicator_type16  DRAW_ARROW
#property indicator_color16 C'242,54,69'
#property indicator_width16 1
//--- 16..17 : trend exhaustion signals
#property indicator_label17 "Completed Bullish Exhaustions"
#property indicator_type17  DRAW_ARROW
#property indicator_color17 C'0,100,0'
#property indicator_width17 2
#property indicator_label18 "Completed Bearish Exhaustions"
#property indicator_type18  DRAW_ARROW
#property indicator_color18 C'145,0,0'
#property indicator_width18 2

//+------------------------------------------------------------------+
//| Enums                                                            |
//+------------------------------------------------------------------+
enum ENUM_PHASE_DISPLAY
  {
   PHASE_COMPLETED = 0, // Completed
   PHASE_DETAILED  = 1, // Detailed
   PHASE_NONE      = 2  // None
  };

enum ENUM_SR_STYLE
  {
   SR_CIRCLES       = 0, // Circles
   SR_STEPLINE      = 1, // Step Line
   SR_STEPLINE_DIAM = 2  // Step Line w/ Diamonds
  };

enum ENUM_RISK_STYLE
  {
   RS_CIRCLES  = 0, // Circles
   RS_STEPLINE = 1  // Step Line
  };

enum ENUM_TRADE_SETUP
  {
   TS_MOMENTUM   = 0, // Momentum
   TS_EXHAUSTION = 1, // Exhaustion
   TS_QUALIFIED  = 2, // Qualified
   TS_NONE       = 3  // None
  };

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "Momentum Phase"
input ENUM_PHASE_DISPLAY InpMomDisplay   = PHASE_COMPLETED;    // Display Phases
input bool               InpShowSR       = true;               // Support & Resistance Levels
input ENUM_SR_STYLE      InpSRStyle      = SR_STEPLINE_DIAM;   // S&R Levels Style
input bool               InpMomRisk      = false;              // Momentum Phase Risk Levels
input ENUM_RISK_STYLE    InpMomRiskStyle = RS_CIRCLES;         // Momentum Risk Levels Style

input group "Trend Exhaustion Phase"
input ENUM_PHASE_DISPLAY InpExhDisplay   = PHASE_COMPLETED;    // Display Phases
input bool               InpExhRisk      = false;              // Trend Exhaustion Phase Risk Levels
input bool               InpExhTarget    = false;              // Trend Exhaustion Phase Target Levels

input group "Trade Setups"
input ENUM_TRADE_SETUP   InpTradeSetup   = TS_NONE;            // Phase Specific Trade Setup Options
input bool               InpWarnings     = false;              // Price Flips against the Phase Specific Trade Setups

input group "Visual"
input int                InpMaxBarsObj   = 2000;               // Max bars back for text labels
input int                InpFontSize     = 8;                  // Count font size
input int                InpArrowShift   = 14;                 // Arrow distance from bar (pixels)

input group "Alerts (evaluated on closed bar)"
input bool               InpAlertSetups  = true;               // Alert: trade setups
input bool               InpAlertLevels  = false;              // Alert: level crossings
input bool               InpAlertPhases  = false;              // Alert: phase completions
input bool               InpAlertTrend   = false;              // Alert: bullish/bearish momentum (new S/R)
input bool               InpAlertPopup   = true;               // Popup alert
input bool               InpAlertPush    = false;              // Push notification
input bool               InpAlertEmail   = false;              // Email

//+------------------------------------------------------------------+
//| Colors (same as original)                                        |
//+------------------------------------------------------------------+
#define CLR_RED    C'242,54,69'
#define CLR_GREEN  C'8,153,129'
#define CLR_BLUE   C'41,98,255'
#define PREFIX     "RVS_"
#define NA_PRICE   EMPTY_VALUE
#define WARMUP     9

//+------------------------------------------------------------------+
//| Buffers                                                          |
//+------------------------------------------------------------------+
double bufRes[], bufSup[], bufResD[], bufSupD[];
double bufBSD[], bufSSD[];
double bufBCT[], bufBCD[], bufSCD[], bufSCT[];
double bufBullMom[], bufBullMomP[], bufBullEarly[];
double bufBearMom[], bufBearMomP[], bufBearEarly[];
double bufBullExh[], bufBearExh[];

//+------------------------------------------------------------------+
//| Per-bar state (replaces Pine "var" + series history)             |
//+------------------------------------------------------------------+
struct State
  {
   // momentum phase (type trb)
   int      bSC, sSC;
   double   bSH, bSL, sSH, sSL;
   bool     pbS, psS;
   double   bSR, sSS;   // resistance / support
   double   bSD, sSD;   // momentum risk levels
   // trend exhaustion phase (type tre)
   int      bCC, sCC;
   double   bC8, bCHt, bCH, bCL, bCLt;
   double   sC8, sCHt, sCH, sCL, sCLt;
   bool     sbC, ssC;
   double   bCT, bCD, sCD, sCT;
   // ta.valuewhen(...) bar indices (-1 = na)
   int      bBl9, bBp9, bB13, sBl9, sBp9, sB13;
   // trade setups
   bool     sbPF, bPFc, ssPF, sPFc, lTrd, sTrd;
   double   bStop, sStop, bTarget, sTarget;
   bool     bRisky, sRisky;
  };

State g_st[];
datetime g_lastAlertBar = 0;

//+------------------------------------------------------------------+
void ResetState(State &s)
  {
   s.bSC = 0; s.sSC = 0;
   s.bSH = 0; s.bSL = 0; s.sSH = 0; s.sSL = 0;
   s.pbS = false; s.psS = false;
   s.bSR = 0; s.sSS = 0; s.bSD = 0; s.sSD = 0;
   s.bCC = 0; s.sCC = 0;
   s.bC8 = NA_PRICE; s.bCHt = 0; s.bCH = 0; s.bCL = 0; s.bCLt = 0;
   s.sC8 = NA_PRICE; s.sCHt = 0; s.sCH = 0; s.sCL = 0; s.sCLt = 0;
   s.sbC = false; s.ssC = false;
   s.bCT = 0; s.bCD = 0; s.sCD = 0; s.sCT = 0;
   s.bBl9 = -1; s.bBp9 = -1; s.bB13 = -1; s.sBl9 = -1; s.sBp9 = -1; s.sB13 = -1;
   s.sbPF = false; s.bPFc = false; s.ssPF = false; s.sPFc = false;
   s.lTrd = false; s.sTrd = false;
   s.bStop = 0; s.sStop = 0; s.bTarget = 0; s.sTarget = 0;
   s.bRisky = false; s.sRisky = false;
  }

//+------------------------------------------------------------------+
//| Helpers                                                          |
//+------------------------------------------------------------------+
string Px(const double v) { return DoubleToString(v, _Digits); }

string SetupName()
  {
   switch(InpTradeSetup)
     {
      case TS_MOMENTUM:   return "Momentum";
      case TS_EXHAUSTION: return "Exhaustion";
      case TS_QUALIFIED:  return "Qualified";
     }
   return "None";
  }

// ta.valuewhen comparisons: na compares false
bool Gt(const int a, const int b) { return a >= 0 && b >= 0 && a > b; }

// f_xLX : close crossing a level
bool CrossLevel(const double c, const double c1, const double lvl)
  {
   return (lvl > c && lvl < c1) || (lvl < c && lvl > c1);
  }

void SetupLinePlot(const int idx, const bool circles, const int width)
  {
   if(circles)
     {
      PlotIndexSetInteger(idx, PLOT_DRAW_TYPE, DRAW_ARROW);
      PlotIndexSetInteger(idx, PLOT_ARROW, 159);
     }
   else
      PlotIndexSetInteger(idx, PLOT_DRAW_TYPE, DRAW_LINE);
   PlotIndexSetInteger(idx, PLOT_LINE_WIDTH, width);
  }

void SetupArrowPlot(const int idx, const int code, const int shift)
  {
   PlotIndexSetInteger(idx, PLOT_ARROW, code);
   PlotIndexSetInteger(idx, PLOT_ARROW_SHIFT, shift);
  }

string BarKey(const datetime t) { return PREFIX + IntegerToString((long)t) + "_"; }

void DrawText(const datetime t, const string tag, const double price, const string txt,
              const color clr, const ENUM_ANCHOR_POINT anchor, const int fontSize,
              const string font = "Arial", const string tooltip = "")
  {
   string name = BarKey(t) + tag;
   if(ObjectFind(0, name) < 0)
      ObjectCreate(0, name, OBJ_TEXT, 0, t, price);
   else
      ObjectMove(0, name, 0, t, price);
   ObjectSetString(0, name, OBJPROP_TEXT, txt);
   ObjectSetString(0, name, OBJPROP_FONT, font);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_BACK, false);
   ObjectSetString(0, name, OBJPROP_TOOLTIP, tooltip == "" ? "\n" : tooltip);
  }

void SendAlert(const string msg)
  {
   if(InpAlertPopup) Alert(msg);
   if(InpAlertPush)  SendNotification(msg);
   if(InpAlertEmail) SendMail("Reversal Signals " + _Symbol, msg);
  }

//+------------------------------------------------------------------+
int OnInit()
  {
   SetIndexBuffer(0,  bufRes,       INDICATOR_DATA);
   SetIndexBuffer(1,  bufSup,       INDICATOR_DATA);
   SetIndexBuffer(2,  bufResD,      INDICATOR_DATA);
   SetIndexBuffer(3,  bufSupD,      INDICATOR_DATA);
   SetIndexBuffer(4,  bufBSD,       INDICATOR_DATA);
   SetIndexBuffer(5,  bufSSD,       INDICATOR_DATA);
   SetIndexBuffer(6,  bufBCT,       INDICATOR_DATA);
   SetIndexBuffer(7,  bufBCD,       INDICATOR_DATA);
   SetIndexBuffer(8,  bufSCD,       INDICATOR_DATA);
   SetIndexBuffer(9,  bufSCT,       INDICATOR_DATA);
   SetIndexBuffer(10, bufBullMom,   INDICATOR_DATA);
   SetIndexBuffer(11, bufBullMomP,  INDICATOR_DATA);
   SetIndexBuffer(12, bufBullEarly, INDICATOR_DATA);
   SetIndexBuffer(13, bufBearMom,   INDICATOR_DATA);
   SetIndexBuffer(14, bufBearMomP,  INDICATOR_DATA);
   SetIndexBuffer(15, bufBearEarly, INDICATOR_DATA);
   SetIndexBuffer(16, bufBullExh,   INDICATOR_DATA);
   SetIndexBuffer(17, bufBearExh,   INDICATOR_DATA);

   for(int p = 0; p < 18; p++)
      PlotIndexSetDouble(p, PLOT_EMPTY_VALUE, EMPTY_VALUE);

   // level plot styles (Circles -> dots, Step Line -> line)
   SetupLinePlot(0, InpSRStyle == SR_CIRCLES, 2);
   SetupLinePlot(1, InpSRStyle == SR_CIRCLES, 2);
   SetupLinePlot(4, InpMomRiskStyle == RS_CIRCLES, 1);
   SetupLinePlot(5, InpMomRiskStyle == RS_CIRCLES, 1);
   for(int p = 6; p <= 9; p++)
      SetupLinePlot(p, true, 1);

   // diamonds (Wingdings 117)
   SetupArrowPlot(2, 117, 0);
   SetupArrowPlot(3, 117, 0);

   // signal arrows: positive shift = down (below bar), negative = up (above bar)
   int sh = MathMax(0, InpArrowShift);
   SetupArrowPlot(10, 233,  sh);        // bullish momentum   ↑
   SetupArrowPlot(11, 225,  sh);        // perfect bullish    ↑ (bold)
   SetupArrowPlot(12, 217,  sh);        // early bullish      ▲
   SetupArrowPlot(13, 234, -sh);        // bearish momentum   ↓
   SetupArrowPlot(14, 226, -sh);        // perfect bearish    ↓ (bold)
   SetupArrowPlot(15, 218, -sh);        // early bearish      ▼
   SetupArrowPlot(16, 171,  sh + 16);   // bullish exhaustion ★
   SetupArrowPlot(17, 171, -sh - 16);   // bearish exhaustion ★

   IndicatorSetString(INDICATOR_SHORTNAME, "Reversal Signals");
   IndicatorSetInteger(INDICATOR_DIGITS, _Digits);
   g_lastAlertBar = 0;
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   ObjectsDeleteAll(0, PREFIX);
   ChartRedraw();
  }

//+------------------------------------------------------------------+
void ClearBuffersAt(const int i)
  {
   bufRes[i] = EMPTY_VALUE;      bufSup[i] = EMPTY_VALUE;
   bufResD[i] = EMPTY_VALUE;     bufSupD[i] = EMPTY_VALUE;
   bufBSD[i] = EMPTY_VALUE;      bufSSD[i] = EMPTY_VALUE;
   bufBCT[i] = EMPTY_VALUE;      bufBCD[i] = EMPTY_VALUE;
   bufSCD[i] = EMPTY_VALUE;      bufSCT[i] = EMPTY_VALUE;
   bufBullMom[i] = EMPTY_VALUE;  bufBullMomP[i] = EMPTY_VALUE;  bufBullEarly[i] = EMPTY_VALUE;
   bufBearMom[i] = EMPTY_VALUE;  bufBearMomP[i] = EMPTY_VALUE;  bufBearEarly[i] = EMPTY_VALUE;
   bufBullExh[i] = EMPTY_VALUE;  bufBearExh[i] = EMPTY_VALUE;
  }

//+------------------------------------------------------------------+
//| Core calculation for one bar (port of the Pine script body)      |
//+------------------------------------------------------------------+
void CalcBar(const int i, const bool drawObj, const datetime &time[],
             const double &open[], const double &high[], const double &low[], const double &close[])
  {
   ClearBuffersAt(i);

   if(i < WARMUP)
     {
      ResetState(g_st[i]);
      return;
     }

   State p = g_st[i - 1];   // previous bar  ([1])
   State s = p;             // current bar (var fields carry over)

   const double o = open[i], h = high[i], l = low[i], c = close[i];
   const datetime t = time[i];

   const bool momShow     = InpMomDisplay != PHASE_NONE;     // BnoShw
   const bool momComplete = InpMomDisplay == PHASE_COMPLETED; // Bcmpltd
   const bool exhShow     = InpExhDisplay != PHASE_NONE;     // noShw
   const bool exhComplete = InpExhDisplay == PHASE_COMPLETED; // cmpltd

   // text offsets for stacked labels
   double rng = 0;
   for(int k = 0; k < 10; k++) rng += high[i - k] - low[i - k];
   rng /= 10.0;

   //================ Momentum Phase =================================
   if(c < close[i - 4])
     {
      s.bSC = (p.bSC == 9) ? 1 : p.bSC + 1;
      s.sSC = 0;
     }
   else
     {
      s.sSC = (p.sSC == 9) ? 1 : p.sSC + 1;
      s.bSC = 0;
     }

   //--- bullish (buy) setup
   s.pbS = (l <= low[i - 3] && l <= low[i - 2]) || (low[i - 1] <= low[i - 3] && low[i - 1] <= low[i - 2]);

   if(drawObj && momShow && !momComplete && s.bSC >= 1 && s.bSC <= 8)
     {
      string txt = IntegerToString(s.bSC);
      if(s.bSC == 8 && s.pbS) txt = "8p";
      DrawText(t, "mc", h, txt, CLR_GREEN, ANCHOR_LOWER, InpFontSize);
     }
   if(momShow && s.bSC == 9 && !s.pbS) bufBullMom[i]   = l;
   if(momShow && s.bSC == 9 &&  s.pbS) bufBullMomP[i]  = l;

   const bool bC8 = (p.bSC == 8 && s.sSC == 1);
   if(momShow && bC8) bufBullEarly[i] = l;

   double sR = high[ArrayMaximum(high, i - 8, 9)];   // ta.highest(9)
   s.bSR = (s.bSC == 9 || bC8) ? sR : (c > p.bSR ? 0.0 : p.bSR);
   if(InpShowSR && s.bSR > 0)
     {
      bufRes[i] = s.bSR;
      if(InpSRStyle == SR_STEPLINE_DIAM && s.bSR != p.bSR) bufResD[i] = s.bSR;
     }

   if(s.bSC == 1) s.bSL = l;
   if(s.bSC > 0)
     {
      s.bSL = MathMin(l, s.bSL);
      if(l == s.bSL) s.bSH = h;
     }

   s.bSD = (s.bSC == 9) ? 2 * s.bSL - s.bSH : ((c < p.bSD || s.sSC == 9) ? 0.0 : p.bSD);
   if(InpMomRisk && s.bSD > 0) bufBSD[i] = s.bSD;

   //--- bearish (sell) setup
   s.psS = (h >= high[i - 3] && h >= high[i - 2]) || (high[i - 1] >= high[i - 3] && high[i - 1] >= high[i - 2]);

   if(drawObj && momShow && !momComplete && s.sSC >= 1 && s.sSC <= 8)
     {
      string txt = IntegerToString(s.sSC);
      if(s.sSC == 8 && s.psS) txt = "8p";
      DrawText(t, "mc", h, txt, CLR_RED, ANCHOR_LOWER, InpFontSize);
     }
   if(momShow && s.sSC == 9 && !s.psS) bufBearMom[i]  = h;
   if(momShow && s.sSC == 9 &&  s.psS) bufBearMomP[i] = h;

   const bool sC8 = (p.sSC == 8 && s.bSC == 1);
   if(momShow && sC8) bufBearEarly[i] = h;

   double sS = low[ArrayMinimum(low, i - 8, 9)];     // ta.lowest(9)
   s.sSS = (s.sSC == 9 || sC8) ? sS : (c < p.sSS ? 0.0 : p.sSS);
   if(InpShowSR && s.sSS > 0)
     {
      bufSup[i] = s.sSS;
      if(InpSRStyle == SR_STEPLINE_DIAM && s.sSS != p.sSS) bufSupD[i] = s.sSS;
     }

   if(s.sSC == 1) s.sSH = h;
   if(s.sSC > 0)
     {
      s.sSH = MathMax(h, s.sSH);
      if(h == s.sSH) s.sSL = l;
     }

   s.sSD = (s.sSC == 9) ? 2 * s.sSH - s.sSL : ((c > p.sSD || s.bSC == 9) ? 0.0 : p.sSD);
   if(InpMomRisk && s.sSD > 0) bufSSD[i] = s.sSD;

   //================ Trend Exhaustion Phase =========================
   //--- bullish (buy) countdown
   const bool bCCc = c <= low[i - 2];
   const bool b13  = bCCc && s.bC8 != NA_PRICE && l >= s.bC8;

   if(s.bSC == 9 && p.bCC == 0 && (s.pbS || p.pbS))
      s.sbC = true;
   else if(s.sSC == 9 || p.bCC == 13 || c > s.bSR)
      s.sbC = false;
   else
      s.sbC = p.sbC;

   s.bCC = s.sbC ? (s.bSC == 9 ? (bCCc ? 1 : 0) : (bCCc ? p.bCC + 1 : p.bCC)) : 0;
   if(s.bCC == 13 && b13) s.bCC = s.bCC - 1;

   if(s.bCC == 8 && s.bCC != p.bCC) s.bC8 = c;

   if(drawObj && exhShow && !exhComplete && s.sbC)
     {
      if(s.bCC != p.bCC && s.bCC >= 1 && s.bCC <= 12)
         DrawText(t, "ec", l, IntegerToString(s.bCC), CLR_GREEN, ANCHOR_UPPER, InpFontSize);
      else if(s.bCC == p.bCC && s.bCC == 12 && b13)
         DrawText(t, "ec", l, "+", CLR_GREEN, ANCHOR_UPPER, InpFontSize);
     }
   if(exhShow && s.sbC && s.bCC != p.bCC && s.bCC == 13) bufBullExh[i] = l;

   if(s.bCC == 1)
     {
      s.bCLt = l;
      s.bCHt = h;
     }
   if(s.sbC)
     {
      s.bCHt = MathMax(h, s.bCHt);
      s.bCLt = MathMin(l, s.bCLt);
      if(h == s.bCHt) s.bCL = l;
      if(l == s.bCLt) s.bCH = h;
     }

   // note: C.sCC / C.bCD here still hold the previous bar's values (as in Pine)
   s.bCT = (s.bCC == 13) ? 2 * s.bCHt - s.bCL
           : ((c > p.bCT || (p.bCD == 0 && p.sCC == 13)) ? 0.0 : p.bCT);
   if(InpExhTarget && s.bCT > 0) bufBCT[i] = s.bCT;

   s.bCD = (s.bCC == 13) ? 2 * s.bCLt - s.bCH
           : ((c < p.bCD || (s.bCT == 0 && p.sCC == 13)) ? 0.0 : p.bCD);
   if(InpExhRisk && s.bCD > 0) bufBCD[i] = s.bCD;

   //--- bearish (sell) countdown
   const bool sCCc = c >= high[i - 2];
   const bool s13  = sCCc && s.sC8 != NA_PRICE && h <= s.sC8;

   if(s.sSC == 9 && p.sCC == 0 && (s.psS || p.psS))
      s.ssC = true;
   else if(s.bSC == 9 || p.sCC == 13 || c < s.sSS)
      s.ssC = false;
   else
      s.ssC = p.ssC;

   s.sCC = s.ssC ? (s.sSC == 9 ? (sCCc ? 1 : 0) : (sCCc ? p.sCC + 1 : p.sCC)) : 0;
   if(s.sCC == 13 && s13) s.sCC = s.sCC - 1;

   if(s.sCC == 8 && s.sCC != p.sCC) s.sC8 = c;

   if(drawObj && exhShow && !exhComplete && s.ssC)
     {
      // shifted further down so it does not overlap a bullish countdown on the same bar
      double y = l - rng * 0.6;
      if(s.sCC != p.sCC && s.sCC >= 1 && s.sCC <= 12)
         DrawText(t, "es", y, IntegerToString(s.sCC), CLR_RED, ANCHOR_UPPER, InpFontSize);
      else if(s.sCC == p.sCC && s.sCC == 12 && s13)
         DrawText(t, "es", y, "+", CLR_RED, ANCHOR_UPPER, InpFontSize);
     }
   if(exhShow && s.ssC && s.sCC != p.sCC && s.sCC == 13) bufBearExh[i] = h;

   if(s.sCC == 1)
     {
      s.sCLt = l;
      s.sCHt = h;
     }
   if(s.ssC)
     {
      s.sCHt = MathMax(h, s.sCHt);
      s.sCLt = MathMin(l, s.sCLt);
      if(h == s.sCHt) s.sCL = l;
      if(l == s.sCLt) s.sCH = h;
     }

   // note: C.bCC is already updated here, C.sCT still holds the previous value (as in Pine)
   s.sCD = (s.sCC == 13) ? 2 * s.sCHt - s.sCL
           : ((c > p.sCD || (p.sCT == 0 && s.bCC == 13)) ? 0.0 : p.sCD);
   if(InpExhRisk && s.sCD > 0) bufSCD[i] = s.sCD;

   s.sCT = (s.sCC == 13) ? 2 * s.sCLt - s.sCH
           : ((c < p.sCT || (s.sCD == 0 && s.bCC == 13)) ? 0.0 : p.sCT);
   if(InpExhTarget && s.sCT > 0) bufSCT[i] = s.sCT;

   //================ Trade Setups ===================================
   // ta.valuewhen(cond, bar_index, 0/1)
   if(s.bSC == 9)  { s.bBp9 = s.bBl9; s.bBl9 = i; }
   if(s.bCC == 13) { s.bB13 = i; }
   if(s.sSC == 9)  { s.sBp9 = s.sBl9; s.sBl9 = i; }
   if(s.sCC == 13) { s.sB13 = i; }

   const bool trdS = InpTradeSetup != TS_NONE;

   //--- short setup
   const bool sQC = Gt(s.sBl9, s.sB13) && Gt(s.sB13, s.sBp9) && Gt(s.sBp9, s.bBl9);
   bool sPFO;
   if(InpTradeSetup == TS_MOMENTUM)        sPFO = (s.sSC == 9 || sC8);
   else if(InpTradeSetup == TS_EXHAUSTION) sPFO = (g_st[i - 5].sCC == 13);
   else                                    sPFO = (s.sSC == 9 && sQC);

   s.ssPF = sPFO ? true : (p.sPFc ? false : p.ssPF);
   s.sPFc = s.ssPF && c < close[i - 4] && close[i - 1] > close[i - 5];

   if(InpTradeSetup == TS_EXHAUSTION)
     { s.sRisky = (s.sCD == 0); s.sStop = s.sRisky ? h : s.sCD; s.sTarget = s.sCT; }
   else
     { s.sRisky = (s.sSD == 0); s.sStop = s.sRisky ? h : s.sSD; s.sTarget = s.sSS; }

   if(s.sPFc && trdS)
     {
      if(drawObj)
        {
         string tt = "Short Trade Setup" + (s.sRisky ? " - Risky" : "") +
                     "\nSignal : Completed " + SetupName() + " plus Bearish Price Flip" +
                     "\nStop : " + Px(s.sStop) + "\nTarget : " + Px(s.sTarget) +
                     "\n\nnot a financial advice, subject to high risk";
         DrawText(t, "ts", h + rng * 0.9, "S", clrGold, ANCHOR_LOWER, InpFontSize + 3, "Arial Black", tt);
        }
      s.sTrd = true;
      s.lTrd = false;
     }

   if(InpWarnings && s.sTrd && o < c && s.sSC == 2 && !s.lTrd)
     {
      if(drawObj)
         DrawText(t, "w1", l - rng * 0.9, "!", clrGold, ANCHOR_UPPER, InpFontSize + 4, "Arial Black",
                  "Warning\nbullish price flip detected");
      s.sTrd = false;
     }
   if(InpWarnings && s.sTrd && o < c && ((p.sSD != 0 && c > p.sSD) || (p.sCD != 0 && c > p.sCD)))
     {
      if(drawObj)
         DrawText(t, "w2", l - rng * 0.9, "!!", clrGold, ANCHOR_UPPER, InpFontSize + 4, "Arial Black",
                  "Critical Warning\nstop/risk level breached");
      s.sTrd = false;
     }

   //--- long setup
   const bool bQC = Gt(s.bBl9, s.bB13) && Gt(s.bB13, s.bBp9) && Gt(s.bBp9, s.sBl9);
   bool bPFO;
   if(InpTradeSetup == TS_MOMENTUM)        bPFO = (s.bSC == 9 || bC8);
   else if(InpTradeSetup == TS_EXHAUSTION) bPFO = (g_st[i - 5].bCC == 13);
   else                                    bPFO = (s.bSC == 9 && bQC);

   s.sbPF = bPFO ? true : (p.bPFc ? false : p.sbPF);
   s.bPFc = s.sbPF && c > close[i - 4] && close[i - 1] < close[i - 5];

   if(InpTradeSetup == TS_EXHAUSTION)
     { s.bRisky = (s.bCD == 0); s.bStop = s.bRisky ? l : s.bCD; s.bTarget = s.bCT; }
   else
     { s.bRisky = (s.bSD == 0); s.bStop = s.bRisky ? l : s.bSD; s.bTarget = s.bSR; }

   if(s.bPFc && trdS)
     {
      if(drawObj)
        {
         string tt = "Long Trade Setup" + (s.bRisky ? " - Risky" : "") +
                     "\nSignal : Completed " + SetupName() + " plus Bullish Price Flip" +
                     "\nStop : " + Px(s.bStop) + "\nTarget : " + Px(s.bTarget) +
                     "\n\nnot a financial advice, subject to high risk";
         DrawText(t, "tl", l - rng * 0.9, "L", clrDodgerBlue, ANCHOR_UPPER, InpFontSize + 3, "Arial Black", tt);
        }
      s.lTrd = true;
      s.sTrd = false;
     }

   if(InpWarnings && s.lTrd && o > c && s.bSC == 2 && !s.sTrd)
     {
      if(drawObj)
         DrawText(t, "w3", h + rng * 0.9, "!", clrGold, ANCHOR_LOWER, InpFontSize + 4, "Arial Black",
                  "Warning\nbearish price flip detected");
      s.lTrd = false;
     }
   if(InpWarnings && s.lTrd && o > c && (c < p.bSD || c < p.bCD))
     {
      if(drawObj)
         DrawText(t, "w4", h + rng * 0.9, "!!", clrGold, ANCHOR_LOWER, InpFontSize + 4, "Arial Black",
                  "Critical Warning\nstop/risk level breached");
      s.lTrd = false;
     }

   g_st[i] = s;
  }

//+------------------------------------------------------------------+
//| Alerts on the last closed bar                                    |
//+------------------------------------------------------------------+
void CheckAlerts(const int i, const double &close[])
  {
   if(i < WARMUP + 1) return;
   State s = g_st[i];
   State p = g_st[i - 1];
   const double c = close[i], c1 = close[i - 1];
   const string sym = _Symbol + " " + EnumToString((ENUM_TIMEFRAMES)_Period);
   const string pTxt = Px(c);

   if(InpAlertSetups && InpTradeSetup != TS_NONE)
     {
      if(s.sPFc)
         SendAlert(sym + " : Short Trade Setup" + (s.sRisky ? " - Risky" : "") +
                   " | Completed " + SetupName() + " + Bearish Price Flip | Stop " + Px(s.sStop) +
                   " | Target " + Px(s.sTarget) + " | Price " + pTxt);
      if(s.bPFc)
         SendAlert(sym + " : Long Trade Setup" + (s.bRisky ? " - Risky" : "") +
                   " | Completed " + SetupName() + " + Bullish Price Flip | Stop " + Px(s.bStop) +
                   " | Target " + Px(s.bTarget) + " | Price " + pTxt);
     }

   if(InpAlertLevels)
     {
      if(InpShowSR && CrossLevel(c, c1, s.bSR))
         SendAlert(sym + " crossing resistance level detected, price " + Px(s.bSR));
      if(InpShowSR && CrossLevel(c, c1, s.sSS))
         SendAlert(sym + " crossing support level detected, price " + Px(s.sSS));
      if(InpMomRisk && (CrossLevel(c, c1, s.bSD) || CrossLevel(c, c1, s.sSD)))
         SendAlert(sym + " crossing momentum risk level detected, price " + pTxt);
      if(InpExhRisk && (CrossLevel(c, c1, s.bCD) || CrossLevel(c, c1, s.sCD)))
         SendAlert(sym + " crossing trend exhaustion risk level detected, price " + pTxt);
     }

   if(InpAlertPhases)
     {
      if(s.bSC == 9)  SendAlert(sym + " bullish momentum phase completion detected, price " + pTxt);
      if(s.sSC == 9)  SendAlert(sym + " bearish momentum phase completion detected, price " + pTxt);
      if(s.bCC == 13) SendAlert(sym + " bullish trend exhaustion phase completion detected, price " + pTxt);
      if(s.sCC == 13) SendAlert(sym + " bearish trend exhaustion phase completion detected, price " + pTxt);
     }

   if(InpAlertTrend)
     {
      if(s.bSR > 0 && p.bSR == 0) SendAlert(sym + " bearish momentum detected, price " + pTxt);
      if(s.sSS > 0 && p.sSS == 0) SendAlert(sym + " bullish momentum detected, price " + pTxt);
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
   if(rates_total < WARMUP + 2) return(0);

   ArraySetAsSeries(time,  false);
   ArraySetAsSeries(open,  false);
   ArraySetAsSeries(high,  false);
   ArraySetAsSeries(low,   false);
   ArraySetAsSeries(close, false);

   if(ArraySize(g_st) != rates_total)
      ArrayResize(g_st, rates_total);

   int start;
   if(prev_calculated <= 0 || prev_calculated > rates_total)
     {
      ObjectsDeleteAll(0, PREFIX);
      start = 0;
     }
   else
      start = prev_calculated - 1;

   const int objFrom = (InpMaxBarsObj > 0) ? rates_total - InpMaxBarsObj : 0;

   for(int i = start; i < rates_total; i++)
     {
      // bar recalculated (live bar): remove its old labels first
      if(prev_calculated > 0)
         ObjectsDeleteAll(0, BarKey(time[i]));
      CalcBar(i, i >= objFrom, time, open, high, low, close);
     }

   // alerts once per new bar, on the bar that just closed
   if(prev_calculated > 0 && time[rates_total - 1] != g_lastAlertBar)
      CheckAlerts(rates_total - 2, close);
   g_lastAlertBar = time[rates_total - 1];

   return(rates_total);
  }
//+------------------------------------------------------------------+
