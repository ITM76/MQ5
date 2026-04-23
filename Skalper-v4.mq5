//+------------------------------------------------------------------+
//|                                                   Skalper-v4.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 17.04.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

#include <Utility-v1.mqh>

// --- Panel settings ---
#define PANEL_NAME "SpreadPanel"
#define LBL_TITLE "LblTitle"
#define LBL_SPREAD "LblSpread"
#define LBL_BUY_H "LblBuyH"
#define LBL_BUY_V "LblBuyV"
#define LBL_SELL_H "LblSellH"
#define LBL_SELL_V "LblSellV"
#define LBL_TOTAL_H "LblTotalH"
#define LBL_TOTAL_V "LblTotalV"
#define LBL_EARN_H "LblEarnH"
#define LBL_EARN_V "LblEarnV"
#define LBL_ANGLE_H "LblAngleH"
#define LBL_ANGLE_V "LblAngleV"

#define LBL_HEDGE_H "LblHedgeH"
#define LBL_HEDGE_V "LblHedgeV"

#define LBL_BUYMAX_H "LblBuyMaxH"
#define LBL_BUYMAX_V "LblBuyMaxV"
#define LBL_SELLMAX_H "LblSellMaxH"
#define LBL_SELLMAX_V "LblSellMaxV"

input int PanelX = 30; // Panel X position
input int PanelY = 30; // Panel Y position

input group "General Settings";
static input int InpMagicnumber = 123456;
static input double lotsProcentage = 0.01;
static input double InpCommission = 7;
static input int MaxSpreadPoints = 15;
static input int MinTakeProfit = 30;
static input int MinStopLossProfit = 30;

double angle = 0;

double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;

double profit = 0.0;

// Hedging tracking
bool inHedge = false;
double hedgeStartProfit = 0.0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   //---
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   CreatePanel();
   UpdatePanel();
   //---
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   //---
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
   GetStatisticsNew();
   GetProfit();
   UpdatePanel();
   //---
   OnTickUpdate(InpMagicnumber);
   Trade();
}

void Trade()
{
   angle = GetMA8Angle_Normalised(_Symbol, PERIOD_CURRENT, 0, 14);
   if (buyOrders == 0 && sellOrders == 0 && spread > MaxSpreadPoints)
      return;

   if (buyOrders == 0 && angle > 15)
   {
      ExecuteTrade("buy", currentTick.ask, lotsProcentage);
      return;
   }
   if (sellOrders == 0 && angle < -15)
   {
      ExecuteTrade("sell", currentTick.bid, lotsProcentage);
      return;
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      if (buyOrders == 1 && currentBuyProfit > 0 && currentBuyProfitMax - currentBuyProfit >= MinStopLossProfit * lotsProcentage && currentBuyProfit >= MinTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("buy", InpMagicnumber);
         return;
      }
      if (buyOrders > 0 && currentBuyProfit < -MinStopLossProfit * lotsProcentage)
      {
         hedgeStartProfit = profit;
         inHedge = true;
         ExecuteTrade("sell", currentTick.bid, lotsProcentage);
         return;
      }
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      if (sellOrders == 1 && currentSellProfit > 0 && currentSellProfitMax - currentSellProfit >= MinStopLossProfit * lotsProcentage && currentSellProfit >= MinTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("sell", InpMagicnumber);
         return;
      }
      if (sellOrders > 0 && currentSellProfit > MinStopLossProfit * lotsProcentage)
      {
         hedgeStartProfit = profit;
         inHedge = true;
         ExecuteTrade("buy", currentTick.ask, lotsProcentage);
         return;
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if (currentSellProfitMax - currentSellProfit >= MinStopLossProfit * lotsProcentage && currentSellProfit >= MinTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("sell", InpMagicnumber);
         return;
      }
      if (currentBuyProfitMax - currentBuyProfit >= MinStopLossProfit * lotsProcentage && currentBuyProfit >= MinTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("buy", InpMagicnumber);
         return;
      }
   }
}
//+------------------------------------------------------------------+

//+------------------------------------------------------------------+
//| Calculate ATR manually (average true range over N bars)          |
//+------------------------------------------------------------------+
double ManualATR(string symbol, ENUM_TIMEFRAMES timeframe, int period, int shift)
{
   double sumTR = 0;
   int bars = 0;
   for (int i = shift; i < shift + period; i++)
   {
      double high = iHigh(symbol, timeframe, i);
      double low = iLow(symbol, timeframe, i);
      double closePrev = iClose(symbol, timeframe, i + 1);
      if (high == 0 || low == 0 || closePrev == 0)
         continue;

      double tr = fmax(high - low, fmax(fabs(high - closePrev), fabs(low - closePrev)));
      sumTR += tr;
      bars++;
   }
   if (bars == 0)
      return 0;
   return sumTR / bars;
}

//+------------------------------------------------------------------+
//| Calculate angle of 8-period SMA normalised by ATR                |
//| Returns angle in degrees (positive = up, negative = down)        |
//+------------------------------------------------------------------+
double GetMA8Angle_Normalised(string symbol, ENUM_TIMEFRAMES timeframe, int shift = 0, int atrPeriod = 14)
{
   if (symbol == "")
      symbol = _Symbol;
   if (timeframe == PERIOD_CURRENT)
      timeframe = Period();

   // --- Calculate 8-period SMA current and previous --------------------
   double sumCurrent = 0, sumPrev = 0;
   for (int i = 0; i < 8; i++)
   {
      double closeCurrent = iClose(symbol, timeframe, shift + i);
      double closePrev = iClose(symbol, timeframe, shift + 1 + i);
      if (closeCurrent == 0 || closePrev == 0)
         return 0.0;
      sumCurrent += closeCurrent;
      sumPrev += closePrev;
   }
   double maCurrent = sumCurrent / 8.0;
   double maPrev = sumPrev / 8.0;
   double slopePrice = maCurrent - maPrev; // price change per bar

   // --- Get ATR value (manually calculated) ----------------------------
   double atrValue = ManualATR(symbol, timeframe, atrPeriod, shift);
   if (atrValue <= 0)
      return 0.0;

   // --- Normalised slope: how many ATRs the SMA moves per bar ---------
   double slopeNorm = slopePrice / atrValue;

   // --- Convert to angle (degrees) ------------------------------------
   double angleRad = atan(slopeNorm);
   double angleDeg = angleRad * 180.0 / M_PI;

   return angleDeg;
}
//+------------------------------------------------------------------+
//| Create panel objects                                             |
//+------------------------------------------------------------------+
//+------------------------------------------------------------------+
//| Helper: create one label                                        |
//+------------------------------------------------------------------+
void MakeLabel(string name, int x, int y, string text, color clr, int fontSize, string font = "Arial")
{
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clr);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, fontSize);
   ObjectSetString(0, name, OBJPROP_FONT, font);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
}

void CreatePanel()
{
   int panelW = 200;
   int panelH = 295;
   int x = PanelX;
   int y = PanelY;

   // Background rectangle
   ObjectCreate(0, PANEL_NAME, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_XSIZE, panelW);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_YSIZE, panelH);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BGCOLOR, (color)0x1E1E1E);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BORDER_COLOR, clrGray);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_BACK, false);
   ObjectSetInteger(0, PANEL_NAME, OBJPROP_SELECTABLE, false);

   // Row 1 – Spread
   MakeLabel(LBL_TITLE, x + 8, y + 8, "Spread:", clrSilver, 9);
   MakeLabel(LBL_SPREAD, x + 90, y + 8, "-- pts", clrYellow, 9, "Arial Bold");

   // Row 2 – Buy
   MakeLabel(LBL_BUY_H, x + 8, y + 43, "Buy P/L:", clrSilver, 9);
   MakeLabel(LBL_BUY_V, x + 90, y + 43, "--", clrLime, 9, "Arial Bold");

   // Row 3 – Sell
   MakeLabel(LBL_SELL_H, x + 8, y + 78, "Sell P/L:", clrSilver, 9);
   MakeLabel(LBL_SELL_V, x + 90, y + 78, "--", clrTomato, 9, "Arial Bold");

   // Row 3.1 – Buy Max
   MakeLabel(LBL_BUYMAX_H, x + 8, y + 98, "Buy Max:", clrSilver, 9);
   MakeLabel(LBL_BUYMAX_V, x + 90, y + 98, "--", clrLime, 9, "Arial Bold");

   // Row 3.2 – Sell Max
   MakeLabel(LBL_SELLMAX_H, x + 8, y + 118, "Sell Max:", clrSilver, 9);
   MakeLabel(LBL_SELLMAX_V, x + 90, y + 118, "--", clrTomato, 9, "Arial Bold");

   // Row 4 – Total
   MakeLabel(LBL_TOTAL_H, x + 8, y + 138, "Total P/L:", clrSilver, 9);
   MakeLabel(LBL_TOTAL_V, x + 90, y + 138, "--", clrWhite, 9, "Arial Bold");

   // Row 5 – Zarada (realized)
   MakeLabel(LBL_EARN_H, x + 8, y + 173, "Zarada:", clrSilver, 9);
   MakeLabel(LBL_EARN_V, x + 90, y + 173, "--", clrAqua, 9, "Arial Bold");

   // Row 6 – MA Angle
   MakeLabel(LBL_ANGLE_H, x + 8, y + 208, "Angle:", clrSilver, 9);
   MakeLabel(LBL_ANGLE_V, x + 90, y + 208, "--", clrWhite, 9, "Arial Bold");

   // Row 7 – Hedge status
   MakeLabel(LBL_HEDGE_H, x + 8, y + 243, "Hedge:", clrSilver, 9);
   MakeLabel(LBL_HEDGE_V, x + 90, y + 243, "--", clrAqua, 9, "Arial Bold");
}

void UpdatePanel()
{
   ObjectSetString(0, LBL_SPREAD, OBJPROP_TEXT, DoubleToString(spread, 0) + " pts");
   ObjectSetString(0, LBL_ANGLE_V, OBJPROP_TEXT, DoubleToString(angle, 2) + "°");
   ObjectSetString(0, LBL_BUY_V, OBJPROP_TEXT, DoubleToString(currentBuyProfit, 2));
   ObjectSetString(0, LBL_SELL_V, OBJPROP_TEXT, DoubleToString(currentSellProfit, 2));
   ObjectSetString(0, LBL_BUYMAX_V, OBJPROP_TEXT, DoubleToString(currentBuyProfitMax, 2));
   ObjectSetString(0, LBL_SELLMAX_V, OBJPROP_TEXT, DoubleToString(currentSellProfitMax, 2));
   ObjectSetString(0, LBL_TOTAL_V, OBJPROP_TEXT, DoubleToString(currentProfit, 2));
   ObjectSetString(0, LBL_EARN_V, OBJPROP_TEXT, DoubleToString(profit, 2));

   // Hedge status prikaz
   string hedgeStatus = "not active (profit recovered)";
   if (inHedge)
   {
      hedgeStatus = "active";
   }
   ObjectSetString(0, LBL_HEDGE_V, OBJPROP_TEXT, hedgeStatus);
}

//+------------------------------------------------------------------+
//| Get statistics                                                   |
//+------------------------------------------------------------------+
void GetStatisticsNew()
{
   currentBuyProfit = 0;
   currentSellProfit = 0;
   currentProfit = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         string symbol = posInfo.Symbol();
         if (symbol == _Symbol && posInfo.Magic() == InpMagicnumber)
         {
            // Calculate total profit for the current symbol and magic number
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (positionType == POSITION_TYPE_BUY)
            {
               currentBuyProfit += PositionGetDouble(POSITION_PROFIT);
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSellProfit += PositionGetDouble(POSITION_PROFIT);
            }
         }
      }
   }
   currentProfit = currentBuyProfit + currentSellProfit;
   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, currentBuyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, currentSellProfit);
}

void GetProfit()
{
   // Realized profit from closed deals (this magic, this symbol)
   profit = 0.0;
   datetime dayStart = StringToTime(TimeToString(TimeCurrent(), TIME_DATE));
   if (HistorySelect(dayStart, TimeCurrent()))
   {
      int total = HistoryDealsTotal();
      for (int i = 0; i < total; i++)
      {
         ulong dticket = HistoryDealGetTicket(i);
         if (HistoryDealGetString(dticket, DEAL_SYMBOL) != _Symbol)
            continue;
         if (HistoryDealGetInteger(dticket, DEAL_MAGIC) != InpMagicnumber)
            continue;
         if (HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_OUT ||
             HistoryDealGetInteger(dticket, DEAL_ENTRY) == DEAL_ENTRY_INOUT)
            profit += HistoryDealGetDouble(dticket, DEAL_PROFIT) + HistoryDealGetDouble(dticket, DEAL_SWAP) - InpCommission * HistoryDealGetDouble(dticket, DEAL_VOLUME);
      }
   }
}