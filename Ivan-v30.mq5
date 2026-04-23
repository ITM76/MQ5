//+------------------------------------------------------------------+
//|                                              HighLowBrackout.mq5 |
//|                                  Copyright 2022, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2022, MetaQuotes Ltd."
#property link "https://www.mql5.com"
#property version "1.00"

//+------------------------------------------------------------------+
//| Include                                                          |
//+------------------------------------------------------------------+
#include <GraphicalPanel.mqh>
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
static input long InpMagicnumber = 123456;
static input double InpLots = 1;
input int InpBars = 20;
input int InpIndexFilter = 0;
input int InpSizeFilter = 0;
input int InpBarsN = 3;
input double InpTakeProfit = 30;
input double InpCommition = 3.25;
input double InpDayProfit = 5000;
input double InpStartHeadgValue = -30;
//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
datetime lastKnownDay = 0;
double high = 0;
double low = 0;
int heighIdx = 0;
int lowIdx = 0;
double highestHigh = 0;
double lowestLow = DBL_MAX;
CTrade trade;
CGraphicalPanel panel;
ulong cntBuy, cntSell;
MqlTick currentTick, previousTick;
double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = DBL_MIN;
double currentSellProfitMax = DBL_MIN;
double dayProfit = 0;
long currentSpreadPoints = 0;
double recoveryPoint = 0;
double recoveryProfit = DBL_MIN;
int ma8, ma20;

double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

ulong buyPos, sellPos;
double buyStartPosition, buySLPosition;
double sellStartPosition, sellSLPosition;
int account, equity;
double fastMA8[], fastMA20[];
int stopTicket = 0;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // set magic number
   trade.SetExpertMagicNumber(InpMagicnumber);
   ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   ma20 = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);
   cntBuy = 0;
   cntSell = 0;
   account = 0;
   equity = 0;
   dayProfit = 0;
   recoveryProfit = DBL_MIN;
   // panel.OnInit();
   return (INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //---
   panel.Destroy();
}
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{

   currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);
   CopyBuffer(ma20, MAIN_LINE, 1, 5, fastMA20);

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   if (newBottom < currentTick.bid && MathAbs(PipsBetwing(newBottom, currentTick.bid)) >= 3 && direction == -1)
   {
      direction = 1;
      top = newTop;
      newTop = DBL_MIN;
   }

   if (newTop > currentTick.ask && MathAbs(PipsBetwing(newTop, currentTick.ask)) >= 3 && direction == 1)
   {
      direction = -1;
      bottom = newBottom;
      newBottom = DBL_MAX;
   }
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

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, InpBars);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);
   if (newBottom != DBL_MAX)
   {
      ObjectDelete(NULL, "newBottom");
      ObjectCreate(NULL, "newBottom", OBJ_TREND, 0, time1, newBottom, time2, newBottom);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_COLOR, clrGreen);
   }
   if (bottom != DBL_MAX)
   {
      ObjectDelete(NULL, "bottom");
      ObjectCreate(NULL, "bottom", OBJ_TREND, 0, time1, bottom, time2, bottom);
      ObjectSetInteger(NULL, "bottom", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "bottom", OBJPROP_COLOR, clrRed);
   }
   if (newTop != DBL_MIN)
   {
      ObjectDelete(NULL, "newTop");
      ObjectCreate(NULL, "newTop", OBJ_TREND, 0, time1, newTop, time2, newTop);
      ObjectSetInteger(NULL, "newTop", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newTop", OBJPROP_COLOR, clrGreen);
   }
   if (top != DBL_MIN)
   {
      ObjectDelete(NULL, "top");
      ObjectCreate(NULL, "top", OBJ_TREND, 0, time1, top, time2, top);
      ObjectSetInteger(NULL, "top", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "top", OBJPROP_COLOR, clrRed);
   }

   GetProfitPositions();

   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);

   Trade();

   Comment("Spred: ", IntegerToString(currentSpreadPoints), "\n",
           "Day profit: ", DoubleToString(dayProfit), "\n",
           "Recovery Profit: ", DoubleToString(recoveryProfit != DBL_MIN ? recoveryProfit + currentProfit : 0), "\n",
           "Current buy profit Max: ", DoubleToString(currentBuyProfitMax), "\n",
           "Current sell profit Max: ", DoubleToString(currentSellProfitMax), "\n");
}
//+----------------------------------------------------------------------------------------------------+
void executeBuy()
{
   trade.Buy(InpLots, _Symbol, currentTick.ask, 0, 0);
   cntBuy = trade.ResultOrder();
   if (cntBuy == stopTicket)
   {
      int stop = 1;
   }
}

void executeSell()
{

   trade.Sell(InpLots, _Symbol, currentTick.bid, 0, 0);
   cntSell = trade.ResultOrder();
   if (cntSell == stopTicket)
   {
      int stop = 1;
   }
}

void Trade()
{
   if (cntBuy == 0 && cntSell == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.ask) > 3)
      {
         Print("***************************************");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.ask) > 3)");
         executeSell();
         currentSellProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.bid) > 3)
      {
         Print("***************************************");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.bid) > 3)");
         executeBuy();
         currentBuyProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
   }
   if ((cntBuy > 0 && cntSell == 0) || (cntSell > 0 && cntBuy == 0))
   {
      if (cntBuy > 0 && cntSell == 0)
      {
         if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20*InpLots && currentBuyProfit >= 20*InpLots)
         {
            Print("***************************************");
            Print("if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20*InpLots && currentBuyProfit >= 20*InpLots)");
            dayProfit += currentBuyProfit - InpCommition;
            processClose(cntBuy);
            if (dayProfit < InpDayProfit)
            {
               executeSell();
               currentSellProfitMax = DBL_MIN;
               dayProfit -= InpCommition;
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30*InpLots && top > currentTick.bid && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)
         {
            Print("***************************************");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30*InpLots && top > currentTick.bid && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)");
            dayProfit += currentBuyProfit - InpCommition;
            recoveryProfit = DBL_MIN;
            processClose(cntBuy);
         }

         if (cntBuy > 0 && currentBuyProfit <= -20*InpLots && recoveryProfit == DBL_MIN)
         {
            Print("***************************************");
            Print("if (cntBuy > 0 && currentBuyProfit <= -20*InpLots && recoveryProfit == DBL_MIN)");
            executeSell();
            currentSellProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition * 2;
         }
      }
      if (cntSell > 0 && cntBuy == 0)
      {
         if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20*InpLots && currentSellProfit >= 20*InpLots)
         {
            Print("***************************************");
            Print("if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20*InpLots && currentSellProfit >= 20*InpLots)");
            dayProfit += currentSellProfit - InpCommition;
            processClose(cntSell);
            if (dayProfit < InpDayProfit)
            {
               executeBuy();
               currentBuyProfitMax = DBL_MIN;
               dayProfit -= InpCommition;
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30*InpLots && bottom < currentTick.ask && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)
         {
            Print("***************************************");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30*InpLots && bottom < currentTick.ask && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)");
            dayProfit += currentSellProfit - InpCommition;
            recoveryProfit = DBL_MIN;
            processClose(cntSell);
         }

         if (cntSell > 0 && currentSellProfit <= -20*InpLots && recoveryProfit == DBL_MIN)
         {
            Print("***************************************");
            Print("if (cntSell > 0 && currentSellProfit <= -20*InpLots && recoveryProfit == DBL_MIN)");
            executeBuy();
            currentBuyProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition * 2;
         }
      }
   }
   if (cntBuy > 0 && cntSell > 0)
   {
      if (cntBuy > 0 && cntSell > 0 && currentTick.ask > fastMA8[0] && currentTick.bid > top && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)
      {
         Print("***************************************");
         Print("if (cntBuy > 0 && cntSell > 0 && currentTick.ask > fastMA8[0] && currentTick.bid > top && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)");
         processClose(cntSell);
         recoveryPoint = currentBuyProfit;
         currentSellProfitMax = DBL_MIN;
         recoveryProfit += currentSellProfit - InpCommition;
         dayProfit += currentSellProfit - InpCommition;
         currentSellProfit = 0;
         currentSellProfitMax = 0;
      }
      if (cntBuy > 0 && cntSell > 0 && currentTick.bid < fastMA8[0] && currentTick.ask < bottom && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)
      {
         Print("***************************************");
         Print("if (cntBuy > 0 && cntSell > 0 && currentTick.bid < fastMA8[0] && currentTick.ask < bottom && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)");
         processClose(cntBuy);
         recoveryPoint = currentSellProfit;
         currentBuyProfit = DBL_MIN;
         recoveryProfit += currentBuyProfit - InpCommition;
         dayProfit += currentBuyProfit - InpCommition;
         currentBuyProfit = 0;
         currentBuyProfitMax = 0;
      }
   }
}

//+----------------------------------------------------------------------------------------------------+
void HighLow1()
{
   // calculate heigh/low
   heighIdx = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBars, 1);
   lowIdx = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpBars, 1);
   high = iHigh(_Symbol, PERIOD_CURRENT, heighIdx);
   low = iLow(_Symbol, PERIOD_CURRENT, lowIdx);

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, InpBars);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

   // heigh
   ObjectDelete(NULL, "high");
   ObjectCreate(NULL, "high", OBJ_TREND, 0, time1, high, time2, high);
   ObjectSetInteger(NULL, "high", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "high", OBJPROP_COLOR, CheckIndexFilter(heighIdx) && CheckSizeFilter() ? clrLime : clrBlack);

   // low
   ObjectDelete(NULL, "low");
   ObjectCreate(NULL, "low", OBJ_TREND, 0, time1, low, time2, low);
   ObjectSetInteger(NULL, "low", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "low", OBJPROP_COLOR, CheckIndexFilter(lowIdx) && CheckSizeFilter() ? clrLime : clrBlack);

   // index filter
   ObjectDelete(NULL, "indexFilter");
   if (InpIndexFilter > 0)
   {
      datetime timeIF1 = iTime(_Symbol, PERIOD_CURRENT, (int)(InpBars - round(InpBars * InpIndexFilter * 0.01)));
      datetime timeIF2 = iTime(_Symbol, PERIOD_CURRENT, (int)(round(InpBars * InpIndexFilter * 0.01)));
      ObjectCreate(NULL, "indexFilter", OBJ_TREND, 0, timeIF1, low, timeIF2, high);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_BACK, true);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_FILL, true);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_COLOR, clrMintCream);
   }

   // text
   ObjectDelete(NULL, "text");
   ObjectCreate(NULL, "text", OBJ_TEXT, 0, time2, low);
   ObjectSetInteger(NULL, "text", OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(NULL, "text", OBJPROP_COLOR, clrWhite);
   ObjectSetString(NULL, "text", OBJPROP_TEXT, "Bars:" + (string)InpBars + " index filter:" + DoubleToString(PipsBetwingHeigthLow(), 0) + " high index:" + (string)heighIdx + " low index:" + (string)lowIdx + " size:" + DoubleToString((high - low) / _Point));
}

void HighLow2()
{
   highestHigh = 0;
   lowestLow = DBL_MAX;
   for (int i = InpBarsN + 1; i < 50; i++)
   {
      double high = iHigh(_Symbol, PERIOD_CURRENT, i);
      if (iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
      {
         highestHigh = MathMax(high, highestHigh);
      }
      double low = iLow(_Symbol, PERIOD_CURRENT, i);
      if (iLowest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
      {
         lowestLow = MathMin(low, lowestLow);
      }
   }

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, 50);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

   // heigh
   ObjectDelete(NULL, "high2");
   ObjectCreate(NULL, "high2", OBJ_TREND, 0, time1, highestHigh, time2, highestHigh);
   ObjectSetInteger(NULL, "high2", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "high2", OBJPROP_COLOR, clrRed);

   // low
   ObjectDelete(NULL, "low2");
   ObjectCreate(NULL, "low2", OBJ_TREND, 0, time1, lowestLow, time2, lowestLow);
   ObjectSetInteger(NULL, "low2", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "low2", OBJPROP_COLOR, clrRed);
}

bool IsNewBar()
{
   static datetime previousTime = 0;
   datetime currentTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if (previousTime != currentTime)
   {
      previousTime = currentTime;
      return true;
   }
   return false;
}

bool IsNewDay()
{
   datetime currentTime = TimeCurrent();              // Get the current server time
   datetime currentDay = currentTime / 86400 * 86400; // Normalize to the start of the day (00:00)

   if (lastKnownDay != currentDay)
   {
      lastKnownDay = currentDay;
      return true;
   }
   return false;
}

double PipsBetwingHeigthLow()
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (high - low) / pipSize;
   return round(pipsDifference * 0.1);
}

double PipsBetwing(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference * 0.1);
}

bool CheckSizeFilter()
{

   if (InpSizeFilter > 0 && (high - low) > InpSizeFilter * _Point)
   {
      return false;
   }

   return true;
}

bool CheckIndexFilter(int index)
{

   if (InpIndexFilter > 0 && (index <= round(InpBars * InpIndexFilter * 0.01) || index > round(InpBars * InpIndexFilter * 0.01)))
   {
      return false;
   }

   return true;
}

bool NormalizePrice(double &price)
{

   double tickSize = 0;
   if (!SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE, tickSize))
   {
      Print("Failed to get tick size!");
      return false;
   }
   price = NormalizeDouble(MathRound(price / tickSize) * tickSize, _Digits);

   return true;
}

void processClose(ulong &position)
{

   if (position <= 0)
      return;
   if (OrderSelect(position))
      return;

   CPositionInfo pos;
   if (!pos.SelectByTicket(position))
   {
      PositionGetDouble(POSITION_PROFIT);
      position = 0;
      return;
   }
   else
   {
      trade.PositionClose(pos.Ticket());
      position = 0;
   }
}

bool GetProfitPositions()
{

   currentProfit = 0;
   currentBuyProfit = 0;
   currentSellProfit = 0;
   CPositionInfo pos;
   if (cntBuy > 0 && pos.SelectByTicket(cntBuy))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentBuyProfit += profit;
   }
   if (cntSell > 0 && pos.SelectByTicket(cntSell))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentSellProfit += profit;
   }
   return true;
}