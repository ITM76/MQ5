#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpLeverage = 1.0;
static input double InpCommission = 3.25;
input double startHeadgingLoss = -20.0;      // Start hedging when loss reaches this value
input double minTakeProfitPerTrade = 20.0;   // Take profit per trade
input double valueChangeToTakeProfit = 20.0; // Total profit to close all trades
input int maxSpreadPoints = 50;              // Maximum spread to allow trading

//--- input parameters
input int InpMAPeriodFast = 8;                          // Fast MA period
input int InpMAPeriodSlow = 20;                         // Slow MA period
input ENUM_MA_METHOD InpMAMethod = MODE_SMA;            // MA method (SMA, EMA, etc.)
input ENUM_APPLIED_PRICE InpAppliedPrice = PRICE_CLOSE; // Applied price

int currentSpreadPoints = 0;
double ma8Angle = 0.0;
double tradingLots = 0;
MqlTick currentTick, previousTick;
datetime dayStart;
double dayValue = 0.0;
double dayValuePrev = -99999;
double buyProfit = 0.0;
double sellProfit = 0.0;
int buyOrders = 0;
int sellOrders = 0;
double currentBuyProfitMax = -99999;
double currentSellProfitMax = -99999;
double currentBuyProfitMin = 99999;
double currentSellProfitMin = 99999;

double buyProfitLast = 0.0;
double sellProfitLast = 0.0;
double currentBuyProfitLastMax = -99999;
double currentSellProfitLastMax = -99999;
double currentBuyProfitLastMin = 99999;
double currentSellProfitLastMin = 99999;

//--- global variables
int maFastHandle; // Handle for fast MA
int maSlowHandle; // Handle for slow MA

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   //--- Create handles for moving averages
   maFastHandle = iMA(_Symbol, _Period, InpMAPeriodFast, 0, InpMAMethod, InpAppliedPrice);
   maSlowHandle = iMA(_Symbol, _Period, InpMAPeriodSlow, 0, InpMAMethod, InpAppliedPrice);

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
   currentSpreadPoints = (int)SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);
   //--- Get current tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   tradingLots = InpLots;
   //--- Calculate and show 8MA angle in comment
   ma8Angle = CalculateMA8Angle();

   dayValue = GetTodayProfit();
   GetStatistics();
   UpdateDayValue();
   DrawData();
   Trade();
}

void Trade()
{

   if (currentSpreadPoints > maxSpreadPoints && buyOrders == 0 && sellOrders == 0)
      return; // Do not trade if spread is too high

   if (buyOrders == 0 && sellOrders == 0)
   {
      //--- Get MA values for previous two completed bars (shift 1 and 2)
      double fastMA[2], slowMA[2];
      if (CopyBuffer(maFastHandle, 0, 1, 2, fastMA) != 2)
      {
         Print("Failed to copy fast MA data");
         return;
      }
      if (CopyBuffer(maSlowHandle, 0, 1, 2, slowMA) != 2)
      {
         Print("Failed to copy slow MA data");
         return;
      }

      if (fastMA[0] > slowMA[0] && fastMA[1] <= slowMA[1])
      {
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         dayValuePrev = dayValue;
         ExecuteTrade("buy");
         return;
      }

      if (fastMA[0] < slowMA[0] && fastMA[1] >= slowMA[1])
      {
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         dayValuePrev = dayValue;
         ExecuteTrade("sell");
         return;
      }
      /*if (ma8Angle > 60.0)
      {
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         dayValuePrev = dayValue;
         ExecuteTrade("buy");
         return;
      }
      else if (ma8Angle < -60.0)
      {
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         dayValuePrev = dayValue;
         ExecuteTrade("sell");
         return;
      }*/
   }

   if ((buyOrders > 1 || sellOrders > 1) && dayValuePrev != -99999)
   {
      if ((dayValue - (buyOrders + sellOrders) * InpCommission * tradingLots) - dayValuePrev >= minTakeProfitPerTrade * tradingLots)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         currentBuyProfitMax = -99999;
         currentBuyProfitMin = 99999;
         currentSellProfitMax = -99999;
         currentSellProfitMin = 99999;
         currentBuyProfitLastMax = -99999;
         currentBuyProfitLastMin = 99999;
         currentSellProfitLastMax = -99999;
         currentSellProfitLastMin = 99999;
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         dayValuePrev = dayValue;
         return;
      }
   }
   if (buyOrders > 0 && sellOrders == 0)
   {

      if (buyProfitLast > 0 && (currentBuyProfitLastMax - buyProfitLast) >= valueChangeToTakeProfit * tradingLots && buyProfitLast >= minTakeProfitPerTrade * tradingLots)
      {
         CloseAllPositiveOrdersOfType("buy");
         currentBuyProfitMax = -99999;
         currentBuyProfitMin = 99999;
         currentSellProfitMax = -99999;
         currentSellProfitMin = 99999;
         currentBuyProfitLastMax = -99999;
         currentBuyProfitLastMin = 99999;
         currentSellProfitLastMax = -99999;
         currentSellProfitLastMin = 99999;
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         for (int i = 0; i < buyOrders; i++)
         {
            ExecuteTrade("sell");
         }
         // ExecuteTrade("sell");
         return;
      }

      if (buyProfitLast < startHeadgingLoss * tradingLots)
      {
         for (int i = 0; i < buyOrders; i++)
         {
            ExecuteTrade("sell");
         }
         return;
      }
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      if (sellProfitLast > 0 && (currentSellProfitLastMax - sellProfitLast) >= valueChangeToTakeProfit * tradingLots && sellProfitLast >= minTakeProfitPerTrade * tradingLots)
      {
         CloseAllPositiveOrdersOfType("sell");
         currentBuyProfitMax = -99999;
         currentBuyProfitMin = 99999;
         currentSellProfitMax = -99999;
         currentSellProfitMin = 99999;
         currentBuyProfitLastMax = -99999;
         currentBuyProfitLastMin = 99999;
         currentSellProfitLastMax = -99999;
         currentSellProfitLastMin = 99999;
         dayValue = GetTodayProfit();
         GetStatistics();
         UpdateDayValue();
         for (int i = 0; i < sellOrders; i++)
         {
            ExecuteTrade("buy");
         }
         // ExecuteTrade("buy");
         return;
      }
      if (sellProfitLast < startHeadgingLoss * tradingLots)
      {
         for (int i = 0; i < sellOrders; i++)
         {
            ExecuteTrade("buy");
         }
         return;
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if ((dayValue - (buyOrders + sellOrders) * InpCommission * tradingLots) - dayValuePrev >= minTakeProfitPerTrade * tradingLots)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         currentBuyProfitMax = -99999;
         currentBuyProfitMin = 99999;
         currentSellProfitMax = -99999;
         currentSellProfitMin = 99999;
         currentBuyProfitLastMax = -99999;
         currentBuyProfitLastMin = 99999;
         currentSellProfitLastMax = -99999;
         currentSellProfitLastMin = 99999;
         return;
      }
      if (buyProfitLast > minTakeProfitPerTrade * tradingLots && (currentBuyProfitLastMax - buyProfitLast) >= valueChangeToTakeProfit * tradingLots)
      {
         ExecuteTrade("sell");
         CloseAllPositiveOrdersOfType("buy");
         ExecuteTrade("buy");
         currentBuyProfitMax = -99999;
         currentBuyProfitMin = 99999;
         currentBuyProfitLastMax = -99999;
         currentBuyProfitLastMin = 99999;
         return;
      }
      if (sellProfitLast > minTakeProfitPerTrade * tradingLots && (currentSellProfitLastMax - sellProfitLast) >= valueChangeToTakeProfit * tradingLots)
      {
         ExecuteTrade("buy");
         CloseAllPositiveOrdersOfType("sell");
         ExecuteTrade("sell");
         currentSellProfitMax = -99999;
         currentSellProfitMin = 99999;
         currentSellProfitLastMax = -99999;
         currentSellProfitLastMin = 99999;
         return;
      }
   }
}

void GetStatistics()
{

   buyProfit = 0;
   sellProfit = 0;
   buyOrders = 0;
   sellOrders = 0;
   buyProfitLast = -99999;
   sellProfitLast = -99999;

   int numPositions = PositionsTotal();
   for (int i = numPositions - 1; i >= 0; i--)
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
               if (buyProfitLast < PositionGetDouble(POSITION_PROFIT))
               {
                  buyProfitLast = PositionGetDouble(POSITION_PROFIT);
               }
               buyProfit += PositionGetDouble(POSITION_PROFIT);
               buyOrders++;
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               if (sellProfitLast < PositionGetDouble(POSITION_PROFIT))
               {
                  sellProfitLast = PositionGetDouble(POSITION_PROFIT);
               }
               sellProfit += PositionGetDouble(POSITION_PROFIT);
               sellOrders++;
            }
         }
      }
   }
   currentBuyProfitMax = MathMax(currentBuyProfitMax, buyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, sellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, buyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, sellProfit);
   currentBuyProfitLastMax = MathMax(currentBuyProfitLastMax, buyProfitLast);
   currentSellProfitLastMax = MathMax(currentSellProfitLastMax, sellProfitLast);
   currentBuyProfitLastMin = MathMin(currentBuyProfitLastMin, buyProfitLast);
   currentSellProfitLastMin = MathMin(currentSellProfitLastMin, sellProfitLast);

   if (buyOrders == 0)
   {
      currentBuyProfitMin = 99999;
      currentBuyProfitMax = -99999;
      currentBuyProfitLastMin = 99999;
      currentBuyProfitLastMax = -99999;
   }
   if (sellOrders == 0)
   {
      currentSellProfitMin = 99999;
      currentSellProfitMax = -99999;
      currentSellProfitLastMin = 99999;
      currentSellProfitLastMax = -99999;
   }
   /* // Count pending orders
    for (int i = 0; i < OrdersTotal(); i++)
    {
       if (ordInfo.SelectByIndex(i))
       {
          if (ordInfo.Symbol() == _Symbol &&
              (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber))
          {
             ENUM_ORDER_TYPE orderType = ordInfo.OrderType();
             if (orderType == ORDER_TYPE_BUY_LIMIT || orderType == ORDER_TYPE_BUY_STOP)
                pendingBuyOrders++;
             else if (orderType == ORDER_TYPE_SELL_LIMIT || orderType == ORDER_TYPE_SELL_STOP)
                pendingSellOrders++;
          }
       }
    }*/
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
   return -angle;
}

void DrawData()
{
   // Spread label
   string labelName = "SpreadLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 20);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Spread:        " + IntegerToString(currentSpreadPoints) + " points");
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // 8MA Angle label
   labelName = "8amAngleLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 40);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "8 am Angle:    " + DoubleToString(ma8Angle));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Day Value label
   labelName = "DayValueLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 60);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Day Value:     " + DoubleToString(dayValue));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Day Value label
   labelName = "DayValuePrevLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 80);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Day Value Prev:     " + (dayValuePrev != -99999 ? DoubleToString(dayValuePrev) : "0.0"));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit label
   labelName = "BuyProfitLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 100);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit:    " + DoubleToString(buyProfit));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit label
   labelName = "SellProfitLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 120);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit:   " + DoubleToString(sellProfit));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Orders label
   labelName = "BuyOrdersLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 140);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Orders:    " + IntegerToString(buyOrders));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Orders label
   labelName = "SellOrdersLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 160);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Orders:   " + IntegerToString(sellOrders));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit Min label
   labelName = "BuyProfitMinLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 180);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit Min: " + DoubleToString(currentBuyProfitMin == 99999 ? 0.0 : currentBuyProfitMin));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit Max label
   labelName = "BuyProfitMaxLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 200);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit Max: " + DoubleToString(currentBuyProfitMax == -99999 ? 0.0 : currentBuyProfitMax));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit Min label
   labelName = "SellProfitMinLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 220);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit Min: " + DoubleToString(currentSellProfitMin == 99999 ? 0.0 : currentSellProfitMin));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit Max label
   labelName = "SellProfitMaxLabel";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 240);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit Max: " + DoubleToString(currentSellProfitMax == -99999 ? 0.0 : currentSellProfitMax));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit label
   labelName = "BuyProfitLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 260);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit:    " + DoubleToString(buyProfitLast));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit label
   labelName = "SellProfitLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 280);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit:   " + DoubleToString(sellProfitLast));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit Min label
   labelName = "BuyProfitMinLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 300);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit Min: " + DoubleToString(currentBuyProfitLastMin == 99999 ? 0.0 : currentBuyProfitLastMin));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Buy Profit Max label
   labelName = "BuyProfitMaxLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 320);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Buy Profit Max: " + DoubleToString(currentBuyProfitLastMax == -99999 ? 0.0 : currentBuyProfitLastMax));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit Min label
   labelName = "SellProfitMinLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 340);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit Min: " + DoubleToString(currentSellProfitLastMin == 99999 ? 0.0 : currentSellProfitLastMin));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);

   // Sell Profit Max label
   labelName = "SellProfitMaxLabelLast";
   ObjectDelete(0, labelName);
   ObjectCreate(0, labelName, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, labelName, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, labelName, OBJPROP_XDISTANCE, 10);
   ObjectSetInteger(0, labelName, OBJPROP_YDISTANCE, 360);
   ObjectSetInteger(0, labelName, OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, labelName, OBJPROP_TEXT, "Sell Profit Max: " + DoubleToString(currentSellProfitLastMax == -99999 ? 0.0 : currentSellProfitLastMax));
   ObjectSetInteger(0, labelName, OBJPROP_COLOR, clrWhite);
}

//+------------------------------------------------------------------+
//| Get today's closed trade profit for current symbol/magic         |
//+------------------------------------------------------------------+
double GetTodayProfit()
{
   double todayProfit = 0.0;

   // Select history for today
   HistorySelect(dayStart, TimeCurrent());

   int total = HistoryDealsTotal();
   for (int i = 0; i < total; i++)
   {
      ulong dealTicket = HistoryDealGetTicket(i);
      if (dealTicket == 0)
         continue;
      if (!HistoryDealSelect(dealTicket))
         continue;
      string symbol = HistoryDealGetString(dealTicket, DEAL_SYMBOL);
      long magic = HistoryDealGetInteger(dealTicket, DEAL_MAGIC);
      datetime closeTime = (datetime)HistoryDealGetInteger(dealTicket, DEAL_TIME);
      int entryType = (int)HistoryDealGetInteger(dealTicket, DEAL_ENTRY);
      double profit = HistoryDealGetDouble(dealTicket, DEAL_PROFIT);
      string positionType = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL";
      /*if (positionType == "BUY")
      {
         buyProfit += profit;
      }
      else if (positionType == "SELL")
      {
         sellProfit += profit;
      }*/
      // Only count closed deals for this symbol, magic, and today
      if (symbol == _Symbol && magic == InpMagicnumber && closeTime >= dayStart && entryType == DEAL_ENTRY_OUT && (positionType == "BUY" || positionType == "SELL"))
         todayProfit += profit - (InpCommission * 2) * tradingLots;
   }
   return todayProfit;
}

void UpdateDayValue()
{
   dayValue += (buyProfit + sellProfit) - (buyOrders + sellOrders) * InpCommission * tradingLots;
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", tradingLots);
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", tradingLots);
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(tradingLots, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute SellStop order: ", trade.ResultRetcodeDescription());
      }
   }
   Print("ExecuteTrade: tradeType=", tradeType, ", TradeID=", tradeId, ", CurrentDrawdown=", AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE));
}

//+------------------------------------------------------------------+
//| Close all orders of specific type                               |
//+------------------------------------------------------------------+
void CloseAllOrdersOfType(string tradeType)
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close SELL position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
   else if (tradeType == "buyStop" || tradeType == "sellStop")
   {
      int orderType = (tradeType == "buyStop") ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
      for (int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if (ordInfo.SelectByIndex(i))
         {
            ENUM_ORDER_TYPE currentOrderType = ordInfo.OrderType();
            if (ordInfo.Symbol() == _Symbol &&
                (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber) &&
                currentOrderType == orderType)
            {
               ulong ticket = ordInfo.Ticket();
               double volume = ordInfo.VolumeCurrent();
               if (trade.OrderDelete(ticket))
                  Print("Deleted ", tradeType, " order: ", ticket);
               else
                  Print("Failed to delete ", tradeType, " order: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

void CloseAllPositiveOrdersOfType(string tradeType)
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY && posProfit - (InpCommission * 2 * tradingLots) > 0)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL && posProfit - (InpCommission * 2 * tradingLots) > 0)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close SELL position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close specific number of orders by type                         |
//+------------------------------------------------------------------+
void CloseOrdersOfTypeByNumber(string tradeType, int numberToClose)
{
   int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   int closedCount = 0;
   for (int i = PositionsTotal() - 1; i >= 0 && closedCount < numberToClose; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         int positionType = (int)PositionGetInteger(POSITION_TYPE);
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
         {
            ulong ticket = posInfo.Ticket();
            if (orderType == POSITION_TYPE_BUY)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed BUY position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close BUY position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
            else if (orderType == POSITION_TYPE_SELL)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed SELL position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close SELL position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}