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

#define BTN_START "BtnStart"
#define BTN_STOP "BtnStop"
#define BTN_BUY "BtnBuy"
#define BTN_SELL "BtnSell"

input int PanelX = 30; // Panel X position
input int PanelY = 30; // Panel Y position

input group "General Settings";
static input int InpMagicnumber = 123456;
static input double lotsProcentage = 0.01;
static input double InpCommission = 7;
input int MaxSpreadPoints = 15;
input int MinTakeProfit = 30;
input int MinForStartingHedge = 20;
input int MinStopLossProfit = 30;
input int MinDifferenceForTakeProfit = 10;
input int MinDifferenceForTakeProfitHedge = 15;
input int RecoveryDistanceMoney = 20;

double angle = 0;

double currentProfit = 0;
double currentSumBuyProfit = 0;
double currentSumSellProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;

double maxPrice = -DBL_MAX;
double minPrice = DBL_MAX;

double profit = 0.0;

// Trading control
bool tradingEnabled = true;

// Hedging tracking
bool inHedge = false;
double hedgeStartProfit = 0.0;
double hedgeRecoveryPoint = 0.0;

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
   OnTickUpdate(InpMagicnumber);
   UpdatePanel();
   UpdateMinMaxAndDrawLines();

   if (tradingEnabled)
      Trade();
}

void Trade()
{
   angle = CalculateMA8Angle();
   // Only check spread if there are no open positions (to avoid excessive log spam)
   static int lastSpreadLogged = -1;
   if (buyOrders == 0 && sellOrders == 0 && spread > MaxSpreadPoints)
   {
      return;
   }

   if (buyOrders == 0 && sellOrders == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < maxPrice - 30 * _Point)
      {
         Print("Trade Decision: Execute SELL. Reason: iClose < MaxPrice - 30 points");
         ExecuteTrade("sell", currentTick.bid, lotsProcentage);
         return;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > minPrice + 30 * _Point)
      {
         Print("Trade Decision: Execute BUY. Reason: iClose > MinPrice + 30 points");
         ExecuteTrade("buy", currentTick.ask, lotsProcentage);
         return;
      }
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      if (!inHedge && currentBuyProfit >= MinTakeProfit * lotsProcentage && currentBuyProfitMax > currentBuyProfit && (currentBuyProfitMax - currentBuyProfit) >= MinDifferenceForTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("buy", InpMagicnumber);
         currentBuyProfitMax = -10000;
         return;
      }
      if (!inHedge && currentBuyProfit <= -MinForStartingHedge * lotsProcentage)
      {
         ExecuteTrade("sell", currentTick.bid, lotsProcentage);
         currentSellProfitMax = -10000;
         return;
      }
      if (inHedge)
      {
         if (buyOrders == 1 && hedgeRecoveryPoint < 0 && hedgeRecoveryPoint > currentBuyProfit && MathAbs(hedgeRecoveryPoint - currentBuyProfit) >= MinDifferenceForTakeProfitHedge * lotsProcentage)
         {
            ExecuteTrade("sell", currentTick.bid, lotsProcentage);
            currentSellProfitMax = -10000;
            return;
         }
         if (buyOrders == 1 && angle > 60 && MathAbs(hedgeRecoveryPoint - currentBuyProfit) >= MinDifferenceForTakeProfitHedge * lotsProcentage)
         {
            ExecuteTrade("sell", currentTick.bid, lotsProcentage);
            currentSellProfitMax = -10000;
            return;
         }
         if (buyOrders > 1)
         {
            if (currentBuyProfit > 0 && currentBuyProfit >= RecoveryDistanceMoney * lotsProcentage)
            {
               CloseAllPositiveOrdersOfType("buy", InpMagicnumber, InpCommission, InpMagicnumber);
               ExecuteTrade("sell", currentTick.bid, lotsProcentage);
               currentSellProfitMax = -10000;
               return;
            }
            /*for (int i = PositionsTotal() - 1; i >= 0; i--)
            {
               if (posInfo.SelectByIndex(i))
               {
                  if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
                  {
                     int type = (int)PositionGetInteger(POSITION_TYPE);
                     double profitTemp = PositionGetDouble(POSITION_PROFIT);

                     if (type == POSITION_TYPE_BUY)
                     {
                        if (profitTemp > 0 && profitTemp >= RecoveryDistanceMoney * lotsProcentage)
                        {
                           ulong ticket = posInfo.Ticket();
                           trade.PositionClose(ticket);
                           ExecuteTrade("sell", currentTick.bid, lotsProcentage);
                           currentSellProfitMax = -10000;
                           break;
                        }
                     }
                  }
               }
            }*/
         }
      }
   }

   if (sellOrders > 0 && buyOrders == 0)
   {
      if (!inHedge && currentSellProfit >= MinTakeProfit * lotsProcentage && currentSellProfitMax > currentSellProfit && (currentSellProfitMax - currentSellProfit) >= MinDifferenceForTakeProfit * lotsProcentage)
      {
         CloseAllOrdersOfType("sell", InpMagicnumber);
         currentSellProfitMax = -10000;
         return;
      }
      if (!inHedge && currentSellProfit <= -MinForStartingHedge * lotsProcentage)
      {
         ExecuteTrade("buy", currentTick.ask, lotsProcentage);
         currentBuyProfitMax = -10000;
         return;
      }
      if (inHedge)
      {
         if (sellOrders == 1 && hedgeRecoveryPoint < 0 && hedgeRecoveryPoint > currentSellProfit && MathAbs(hedgeRecoveryPoint - currentSellProfit) >= MinDifferenceForTakeProfitHedge * lotsProcentage)
         {
            ExecuteTrade("buy", currentTick.ask, lotsProcentage);
            currentBuyProfitMax = -10000;
            return;
         }
         if (sellOrders == 1 && angle < -60 && MathAbs(hedgeRecoveryPoint - currentSellProfit) >= MinDifferenceForTakeProfitHedge * lotsProcentage)
         {
            ExecuteTrade("buy", currentTick.ask, lotsProcentage);
            currentBuyProfitMax = -10000;
            return;
         }
         if (sellOrders > 1)
         {
            if (currentSellProfit > 0 && currentSellProfit >= RecoveryDistanceMoney * lotsProcentage)
            {
               CloseAllPositiveOrdersOfType("sell", InpMagicnumber, InpCommission, InpMagicnumber);
               ExecuteTrade("buy", currentTick.ask, lotsProcentage);
               currentBuyProfitMax = -10000;
               return;
            }
            /*for (int i = PositionsTotal() - 1; i >= 0; i--)
            {
               if (posInfo.SelectByIndex(i))
               {
                  if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
                  {
                     int type = (int)PositionGetInteger(POSITION_TYPE);
                     double profitTemp = PositionGetDouble(POSITION_PROFIT);

                     if (type == POSITION_TYPE_SELL)
                     {
                        if (profitTemp > 0 && profitTemp >= RecoveryDistanceMoney * lotsProcentage)
                        {
                           ulong ticket = posInfo.Ticket();
                           trade.PositionClose(ticket);
                           ExecuteTrade("buy", currentTick.bid, lotsProcentage);
                           currentBuyProfitMax = -10000;
                           break;
                        }
                     }
                  }
               }
            }*/
         }
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if (currentBuyProfit > MinTakeProfit * lotsProcentage && currentBuyProfitMax > currentBuyProfit && (currentBuyProfitMax - currentBuyProfit) >= MinDifferenceForTakeProfit * lotsProcentage)
      {
         ExecuteTrade("sell", currentTick.bid, lotsProcentage);
         CloseAllOrdersOfType("buy", InpMagicnumber);

         currentBuyProfitMax = -10000;
         hedgeRecoveryPoint = currentSellProfit;
         inHedge = true;
         return;
      }
      if (currentSellProfit > MinTakeProfit * lotsProcentage && currentSellProfitMax > currentSellProfit && (currentSellProfitMax - currentSellProfit) >= MinDifferenceForTakeProfit * lotsProcentage)
      {
         ExecuteTrade("buy", currentTick.ask, lotsProcentage);
         CloseAllOrdersOfType("sell", InpMagicnumber);

         currentSellProfitMax = -10000;
         hedgeRecoveryPoint = currentBuyProfit;
         inHedge = true;
         return;
      }
   }
}
//+------------------------------------------------------------------+

void UpdateMinMaxAndDrawLines()
{
   MqlTick tick;
   if (SymbolInfoTick(_Symbol, tick))
   {
      double price = (tick.ask + tick.bid) / 2.0;
      double point = _Point;

      // Reset max if price is 20 points above min and min/max distance >= 60 points
      if (minPrice != DBL_MAX && price >= minPrice + 20 * point && MathAbs(maxPrice - minPrice) >= 60 * point)
      {
         maxPrice = price;
         minPrice = price;
      }
      // Reset min if price is 20 points below max and min/max distance >= 60 points
      else if (maxPrice != -DBL_MAX && price <= maxPrice - 20 * point && MathAbs(maxPrice - minPrice) >= 60 * point)
      {
         minPrice = price;
         maxPrice = price;
      }
      else
      {
         if (price > maxPrice)
            maxPrice = price;
         if (price < minPrice)
            minPrice = price;
      }
   }

   //--- Draw/update lines for max and min
   string maxLine = "MAX_LINE";
   string minLine = "MIN_LINE";
   long chartId = ChartID();

   // Max line
   if (ObjectFind(chartId, maxLine) < 0)
      ObjectCreate(chartId, maxLine, OBJ_HLINE, 0, 0, maxPrice);
   ObjectSetDouble(chartId, maxLine, OBJPROP_PRICE, maxPrice);
   ObjectSetInteger(chartId, maxLine, OBJPROP_COLOR, clrRed);

   // Min line
   if (ObjectFind(chartId, minLine) < 0)
      ObjectCreate(chartId, minLine, OBJ_HLINE, 0, 0, minPrice);
   ObjectSetDouble(chartId, minLine, OBJPROP_PRICE, minPrice);
   ObjectSetInteger(chartId, minLine, OBJPROP_COLOR, clrGreen);
}

// Calculate the angle of the 8-period MA
double CalculateMA8Angle()
{
   int maPeriod = 8;
   double angle = 0.0;
   int maHandle = iMA(_Symbol, PERIOD_CURRENT, maPeriod, 0, MODE_SMA, PRICE_CLOSE);
   if (maHandle == INVALID_HANDLE)
      return 0.0;

   double maBuf[2];
   if (CopyBuffer(maHandle, 0, 0, 2, maBuf) == 2)
   {
      double delta = maBuf[0] - maBuf[1];
      angle = MathArctan(delta / _Point) * 180.0 / M_PI;
   }
   IndicatorRelease(maHandle);
   return angle;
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
   int panelW = 270;
   int panelH = 320;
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

   // Start Button
   ObjectCreate(0, BTN_START, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, BTN_START, OBJPROP_XDISTANCE, x + 8);
   ObjectSetInteger(0, BTN_START, OBJPROP_YDISTANCE, y + 270);
   ObjectSetInteger(0, BTN_START, OBJPROP_XSIZE, 60);
   ObjectSetInteger(0, BTN_START, OBJPROP_YSIZE, 20);
   ObjectSetString(0, BTN_START, OBJPROP_TEXT, "Start");
   ObjectSetInteger(0, BTN_START, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, BTN_START, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, BTN_START, OBJPROP_SELECTABLE, true);

   // Stop Button
   ObjectCreate(0, BTN_STOP, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_XDISTANCE, x + 80);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_YDISTANCE, y + 270);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_XSIZE, 60);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_YSIZE, 20);
   ObjectSetString(0, BTN_STOP, OBJPROP_TEXT, "Stop");
   ObjectSetInteger(0, BTN_STOP, OBJPROP_COLOR, clrRed);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, BTN_STOP, OBJPROP_SELECTABLE, true);

   // Buy Button
   ObjectCreate(0, BTN_BUY, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_XDISTANCE, x + 8);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_YDISTANCE, y + 295);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_XSIZE, 60);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_YSIZE, 20);
   ObjectSetString(0, BTN_BUY, OBJPROP_TEXT, "Buy");
   ObjectSetInteger(0, BTN_BUY, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, BTN_BUY, OBJPROP_SELECTABLE, true);

   // Sell Button
   ObjectCreate(0, BTN_SELL, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_XDISTANCE, x + 80);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_YDISTANCE, y + 295);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_XSIZE, 60);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_YSIZE, 20);
   ObjectSetString(0, BTN_SELL, OBJPROP_TEXT, "Sell");
   ObjectSetInteger(0, BTN_SELL, OBJPROP_COLOR, clrOrangeRed);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, BTN_SELL, OBJPROP_SELECTABLE, true);
}
//+------------------------------------------------------------------+
//| Chart event handler for button clicks                           |
//+------------------------------------------------------------------+
void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if (id == CHARTEVENT_OBJECT_CLICK)
   {
      if (sparam == BTN_START)
      {
         tradingEnabled = true;
         Print("Trading enabled");
      }
      else if (sparam == BTN_STOP)
      {
         tradingEnabled = false;
         CloseAllOrdersOfType("buy", InpMagicnumber);
         CloseAllOrdersOfType("sell", InpMagicnumber);
         Print("Trading disabled");
      }
      else if (sparam == BTN_BUY)
      {
         // Manual Buy
         ExecuteTrade("buy", SymbolInfoDouble(_Symbol, SYMBOL_ASK), lotsProcentage);
         Print("Manual Buy executed");
      }
      else if (sparam == BTN_SELL)
      {
         // Manual Sell
         ExecuteTrade("sell", SymbolInfoDouble(_Symbol, SYMBOL_BID), lotsProcentage);
         Print("Manual Sell executed");
      }
   }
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
   currentBuyProfit = -1000000;  // Initialize to a very low value
   currentSellProfit = -1000000; // Initialize to a very low value
   currentProfit = 0;
   currentSumBuyProfit = 0;
   currentSumSellProfit = 0;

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
               currentSumBuyProfit += PositionGetDouble(POSITION_PROFIT);
               if (currentBuyProfit < PositionGetDouble(POSITION_PROFIT))
               {
                  currentBuyProfit = PositionGetDouble(POSITION_PROFIT);
               }
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSumSellProfit += PositionGetDouble(POSITION_PROFIT);
               if (currentSellProfit < PositionGetDouble(POSITION_PROFIT))
               {
                  currentSellProfit = PositionGetDouble(POSITION_PROFIT);
               }
            }
         }
      }
   }
   currentProfit = currentSumBuyProfit + currentSumSellProfit;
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