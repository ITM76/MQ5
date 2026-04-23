//+------------------------------------------------------------------+
//|                                                   Scalper-v2.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 07.04.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

#include <Utility-v1.mqh>

input group "General Settings";
static input int InpMagicnumber = 123456;
static input int lotsProcentage = 10;
static input double InpLeverage = 1.0;
static input double InpCommission = 7;
static input int MaxSpreadPoints = 10;
input int StartDistancePoints = 30;
input int RecoveryDistanceMoney = 20;
input int TakeProfitMoney = 30;

//--- input parameters
input int MAPeriod = 8;                   // Moving Average Period
input ENUM_MA_METHOD MAMethod = MODE_SMA; // Moving Average Method
input int AnglePeriod = 5;                // Period for angle calculation

//--- global variables
int maHandle;
double maBuffer[];
double angleBuffer[];

double recoveryProfit = DBL_MIN;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;
double buyProfit = 0;
double sellProfit = 0;
double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double recoveryPoint = DBL_MIN;
double lots = 0.01;

double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

double g_lastCrossPrice = 0.0;
datetime g_lastCrossTime = 0;
double g_prevCrossPrice = 0.0;
datetime g_prevCrossTime = 0;
// Store last processed candle time for crossing logic
datetime g_lastCandleTime = 0;

double ma8Angle = 0;

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   maHandle = iMA(_Symbol, _Period, MAPeriod, 0, MAMethod, PRICE_CLOSE);

   //--- set arrays as series
   ArraySetAsSeries(maBuffer, true);
   ArraySetAsSeries(angleBuffer, true);

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   if (maHandle != INVALID_HANDLE)
   {
      IndicatorRelease(maHandle);
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
   // lots = CalculateLotSize(lotsProcentage);

   if (currentTick.ask > newTop)
   {
      newTop = currentTick.ask;
      direction = 1;
   }
   if (currentTick.bid < newBottom)
   {
      newBottom = currentTick.bid;
      direction = -1;
   }
   if (newBottom < currentTick.bid && PipsBetween(newBottom, currentTick.bid) >= 30 && direction == -1)
   {
      direction = 1;
      top = newTop;
      newTop = DBL_MIN;
   }

   if (newTop > currentTick.ask && PipsBetween(newTop, currentTick.ask) >= 30 && direction == 1)
   {
      direction = -1;
      bottom = newBottom;
      newBottom = DBL_MAX;
   }

   //--- Get MA values
   if (CopyBuffer(maHandle, 0, 0, AnglePeriod + 2, maBuffer) < AnglePeriod + 2)
   {
      Print("Error copying MA buffer");
      return;
   }

   //--- Calculate and show 8MA angle in comment
   ma8Angle = CalculateMA8Angle();

   GetStatisticsNew();
   OnTickUpdate(InpMagicnumber);
   Trade();
}

void Trade()
{
   if (spread > MaxSpreadPoints && buyOrders + sellOrders == 0)
   {
      return;
   }

   double currentMA = maBuffer[1];
   if (buyOrders == 0 && sellOrders == 0)
   {

      if (iClose(_Symbol, PERIOD_CURRENT, 1) < currentMA && currentMA > currentTick.ask && PipsBetween(currentMA, currentTick.ask) > StartDistancePoints)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) < currentMA && PipsBetween(currentMA, currentTick.ask) > StartDistancePoints)");
         Print("------------------------------------------------------------------------------------------------");
         ExecuteTrade("sell", currentTick.bid, lots);
         currentSellProfitMax = DBL_MIN;
         return;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > currentMA && currentMA > currentTick.bid && PipsBetween(currentMA, currentTick.bid) > StartDistancePoints)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) > currentMA && PipsBetween(currentMA, currentTick.bid) > StartDistancePoints)");
         Print("------------------------------------------------------------------------------------------------");
         ExecuteTrade("buy", currentTick.ask, lots);
         currentBuyProfitMax = DBL_MIN;
         return;
      }
   }
   if ((buyOrders > 0 && sellOrders == 0) || (sellOrders > 0 && buyOrders == 0))
   {
      if (buyOrders > 0 && sellOrders == 0)
      {
         if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= TakeProfitMoney * lots * InpLeverage && currentBuyProfit >= TakeProfitMoney * lots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= TakeProfitMoney * lots * InpLeverage && currentBuyProfit >= TakeProfitMoney * lots * InpLeverage)");
            Print("------------------------------------------------------------------------------------------------");
            CloseAllOrdersOfType("buy", InpMagicnumber);
            ExecuteTrade("sell", currentTick.bid, lots);
            currentSellProfitMax = DBL_MIN;
            return;
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= TakeProfitMoney * lots * InpLeverage && top > currentTick.bid && PipsBetween(top, currentTick.bid) >= StartDistancePoints)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= TakeProfitMoney * lots * InpLeverage && top > currentTick.bid && PipsBetween(top, currentTick.bid) >= StartDistancePoints)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit = DBL_MIN;
            CloseAllOrdersOfType("buy", InpMagicnumber);
            return;
         }

         if (buyOrders > 0 && currentBuyProfit <= -RecoveryDistanceMoney * lots * InpLeverage && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (buyOrders > 0 && currentBuyProfit <= -RecoveryDistanceMoney * lots * InpLeverage && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            ExecuteTrade("sell", currentTick.bid, lots);
            currentSellProfitMax = DBL_MIN;
            recoveryProfit -= InpCommission;
            return;
         }
      }
      if (sellOrders > 0 && buyOrders == 0)
      {
         if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= TakeProfitMoney * lots * InpLeverage && currentSellProfit >= TakeProfitMoney * lots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= TakeProfitMoney * lots * InpLeverage && currentSellProfit >= TakeProfitMoney * lots * InpLeverage)");
            Print("------------------------------------------------------------------------------------------------");
            CloseAllOrdersOfType("sell", InpMagicnumber);
            ExecuteTrade("buy", currentTick.ask, lots);
            currentBuyProfitMax = DBL_MIN;
            return;
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= TakeProfitMoney * lots * InpLeverage && bottom < currentTick.ask && PipsBetween(bottom, currentTick.ask) >= StartDistancePoints)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= TakeProfitMoney * lots * InpLeverage && bottom < currentTick.ask && PipsBetween(bottom, currentTick.ask) >= StartDistancePoints)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit = DBL_MIN;
            CloseAllOrdersOfType("sell", InpMagicnumber);
            return;
         }

         if (sellOrders > 0 && currentSellProfit <= -RecoveryDistanceMoney * lots * InpLeverage && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (sellOrders > 0 && currentSellProfit <= -RecoveryDistanceMoney * lots * InpLeverage && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            ExecuteTrade("buy", currentTick.ask, lots);
            currentBuyProfitMax = DBL_MIN;
            recoveryProfit -= InpCommission;
            return;
         }
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if (currentTick.ask > currentMA && currentTick.bid > top && PipsBetween(top, currentTick.bid) >= StartDistancePoints)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (currentTick.ask > currentMA && currentTick.bid > top && PipsBetween(top, currentTick.bid) >= StartDistancePoints)");
         Print("------------------------------------------------------------------------------------------------");
         CloseAllOrdersOfType("sell", InpMagicnumber);
         recoveryPoint = currentBuyProfit;
         currentSellProfitMax = DBL_MIN;
         recoveryProfit += currentSellProfit;
         currentSellProfit = 0;
         currentSellProfitMax = 0;
         return;
      }
      if (currentTick.bid < currentMA && currentTick.ask < bottom && PipsBetween(bottom, currentTick.ask) >= StartDistancePoints)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (currentTick.bid < currentMA && currentTick.ask < bottom && PipsBetween(bottom, currentTick.ask) >= StartDistancePoints)");
         Print("------------------------------------------------------------------------------------------------");
         CloseAllOrdersOfType("buy", InpMagicnumber);
         recoveryPoint = currentSellProfit;
         currentBuyProfitMax = DBL_MIN;
         recoveryProfit += currentBuyProfit;
         currentBuyProfit = 0;
         currentBuyProfitMax = 0;
         return;
      }
   }
}
//+------------------------------------------------------------------+

// Handle crossing logic and return info string for comment
string UpdateCrossingInfo()
{
   int maPeriod = 8;
   int maHandle = iMA(_Symbol, PERIOD_CURRENT, maPeriod, 0, MODE_SMA, PRICE_CLOSE);
   double maBuf[2];
   double price = 0.0;
   MqlTick tick;
   if (SymbolInfoTick(_Symbol, tick))
      price = (tick.ask + tick.bid) / 2.0;

   datetime lastCandleTime = iTime(_Symbol, PERIOD_CURRENT, 1);

   static int prevCrossDir = 0;
   bool crossingUpdated = false;
   if (g_lastCandleTime != lastCandleTime)
   {
      g_lastCandleTime = lastCandleTime;

      if (maHandle != INVALID_HANDLE && CopyBuffer(maHandle, 0, 1, 2, maBuf) == 2)
      {
         double prevOpen = iOpen(_Symbol, PERIOD_CURRENT, 1);
         double prevClose = iClose(_Symbol, PERIOD_CURRENT, 1);
         double prevMA = maBuf[1];

         bool isValidCross = ((prevOpen > prevMA && prevClose < prevMA) || (prevOpen < prevMA && prevClose > prevMA));

         int crossDir = 0;
         if (prevClose > prevMA)
            crossDir = 1;
         else if (prevClose < prevMA)
            crossDir = -1;

         if (isValidCross && prevCrossDir != 0 && crossDir != prevCrossDir)
         {
            g_prevCrossPrice = g_lastCrossPrice;
            g_prevCrossTime = g_lastCrossTime;

            g_lastCrossPrice = prevClose;
            g_lastCrossTime = lastCandleTime;
            crossingUpdated = true;
         }
         prevCrossDir = crossDir;
         IndicatorRelease(maHandle);
      }
   }

   // Mark last crossing on chart
   string crossMark = "LAST_CROSS_MARK";
   long chartId = ChartID();
   if (ObjectFind(chartId, crossMark) < 0 || crossingUpdated)
   {
      ObjectDelete(chartId, crossMark);
      if (g_lastCrossPrice != 0.0 && g_lastCrossTime != 0)
      {
         ObjectCreate(chartId, crossMark, OBJ_VLINE, 0, g_lastCrossTime, g_lastCrossPrice);
         ObjectSetInteger(chartId, crossMark, OBJPROP_COLOR, clrBlue);
         ObjectSetInteger(chartId, crossMark, OBJPROP_WIDTH, 2);
         ObjectSetInteger(chartId, crossMark, OBJPROP_BACK, false);
      }
   }

   string crossInfo = "";
   if (g_lastCrossPrice != 0.0)
   {
      crossInfo = "Last cross price: " + DoubleToString(g_lastCrossPrice, _Digits) +
                  " at " + TimeToString(g_lastCrossTime, TIME_SECONDS);

      if (g_prevCrossPrice != 0.0)
      {
         double pointDist = MathAbs(g_lastCrossPrice - g_prevCrossPrice) / _Point;
         crossInfo += "\nPoint distance between last and previous cross: " + DoubleToString(pointDist, 1);
      }
   }
   return crossInfo;
}

// Calculate the angle of the 8-period MA
double CalculateMA8Angle()
{
   int maPeriod = 8;
   double angle = 0.0;
   if (maHandle == INVALID_HANDLE)
      return 0.0;

   double maBuf[2];
   if (CopyBuffer(maHandle, 0, 0, 2, maBuf) == 2)
   {
      double delta = maBuf[0] - maBuf[1];
      angle = MathArctan(delta / _Point) * 180.0 / M_PI;
   }
   return angle;
}

//+------------------------------------------------------------------+
//| Get statistics                                                   |
//+------------------------------------------------------------------+
void GetStatisticsNew()
{
   currentBuyProfit = 0;
   currentSellProfit = 0;
   currentProfit = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;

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
