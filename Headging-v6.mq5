#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpLeverage = 1.0;
static input double InpCommission = 1.4;

double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
int numberOfBuyPositions = 0;
int numberOfSellPositions = 0;
int currentSpreadPoints = 0;

double recoveryProfit = DBL_MIN;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;
double buyProfit = 0;
double sellProfit = 0;
double recoveryProfitPoint = 0;
double buyPositionPrice = 0;
double buyStopPositionPrice = 0;
double sellPositionPrice = 0;
double sellStopPositionPrice = 0;

int pendingBuyOrders = 0;
int pendingSellOrders = 0;

double buyLastPositionPrice = 0;
double sellLastPositionPrice = 0;

double tradingLots = 0;
MqlTick currentTick, previousTick;

int ma8, ma20;
double fastMA8[], fastMA20[];

input int InpBars = 20;
double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   ma20 = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);

   return (INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
}

void OnTick()
{
   tradingLots = InpLots;
   // currentSpreadPoints = (int)SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);
   CopyBuffer(ma20, MAIN_LINE, 1, 5, fastMA20);

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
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

   currentSpreadPoints = PipsBetween(currentTick.ask, currentTick.bid);
   GetStatistics();
   DrawLevels();
   Trade();
}

void Trade()
{
   if (currentSpreadPoints > 10)
   {
      if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
      {
      }
      else
      {
         return;
      }
   }
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      if (currentTick.bid > bottom && PipsBetween(currentTick.bid, bottom) >= 20 && PipsBetween(currentTick.bid, bottom) < 30 && iLow(_Symbol, PERIOD_CURRENT, 1) > currentTick.bid)
      {
         Print("if (currentTick.bid > bottom && PipsBetween(currentTick.bid, bottom) >= 20 && PipsBetween(currentTick.bid, bottom) < 30 && iLow(_Symbol, PERIOD_CURRENT, 1) > currentTick.bid)");
         ExecuteTrade("buy");
         ExecuteTrade("sellStop", currentTick.bid - 40 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
         return;
      }
      if (currentTick.ask < top && PipsBetween(top, currentTick.ask) >= 20 && PipsBetween(top, currentTick.ask) < 30 && iHigh(_Symbol, PERIOD_CURRENT, 1) > currentTick.ask)
      {
         Print("if (currentTick.ask < top && PipsBetween(top, currentTick.ask) >= 20 && PipsBetween(top, currentTick.ask) < 30 && iHigh(_Symbol, PERIOD_CURRENT, 1) > currentTick.bid)");
         ExecuteTrade("sell");
         ExecuteTrade("buyStop", currentTick.ask + 40 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
         return;
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0)
   {
      if (currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * InpLots * InpLeverage && currentBuyProfit > 0)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sellStop");
         currentBuyProfitMax = DBL_MIN;
         ExecuteTrade("sell");
         ExecuteTrade("buyStop", currentTick.ask + 40 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
         return;
      }
      if (currentBuyProfit <= -20 * InpLots * InpLeverage)
      {
         ExecuteTrade("sell");
         CloseAllOrdersOfType("sellStop");
         return;
      }
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0)
   {
      if (currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * InpLots * InpLeverage && currentSellProfit > 0)
      {
         CloseAllOrdersOfType("sell");
         CloseAllOrdersOfType("buyStop");
         currentSellProfitMax = DBL_MIN;
         ExecuteTrade("buy");
         ExecuteTrade("sellStop", currentTick.bid - 40 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
         return;
         if (currentSellProfit <= -20 * InpLots * InpLeverage)
         {
            ExecuteTrade("buy");
            CloseAllOrdersOfType("buyStop");
            return;
         }
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
   {
      if (currentBuyProfit > 20 * InpLots * InpLeverage)
      {
         CloseAllOrdersOfType("sell");
      }
      if (currentSellProfit > 20 * InpLots * InpLeverage)
      {
         CloseAllOrdersOfType("buy");
      }
   }
}

void GetStatistics()
{

   currentBuyProfit = 0;
   currentSellProfit = 0;
   numberOfBuyPositions = 0;
   numberOfSellPositions = 0;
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
               numberOfBuyPositions++;
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSellProfit += PositionGetDouble(POSITION_PROFIT);
               numberOfSellPositions++;
            }
         }
      }
   }
   currentProfit = currentBuyProfit + currentSellProfit;
   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, currentBuyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, currentSellProfit);

   // Count pending orders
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
   }
}

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return MathAbs(pipsDifference);
}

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
               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                     Print("Closed BUY position: ", ticket);
                  else
                     Print("Failed to close BUY position: ", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                     Print("Closed SELL position: ", ticket);
                  else
                     Print("Failed to close SELL position: ", ticket, " - ", trade.ResultRetcodeDescription());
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

void ExecuteTrade(string tradeType, double price = 0.0)
{
   /*if (!isTradingAllowed && recoveryProfit == DBL_MIN)
   {
      Print("Trading is not allowed at this time.");
      return;
   }*/

   if (tradeType == "buy")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, 0, 0))
      {
         buyPositionPrice = currentTick.ask;
         Print("Buy order executed successfully.");
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(tradingLots, price, _Symbol, 0, 0))
      {
         buyStopPositionPrice = price;
         Print("BuyStop order executed successfully at price: ", DoubleToString(price));
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, 0, 0))
      {
         sellPositionPrice = currentTick.bid;
         Print("Sell order executed successfully.");
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(tradingLots, price, _Symbol, 0, 0))
      {
         sellStopPositionPrice = price;
         Print("SellStop order executed successfully at price: ", DoubleToString(price));
      }
      else
      {
         Print("Failed to execute SellStop order: ", trade.ResultRetcodeDescription());
      }
   }
   ulong newTrade = trade.ResultOrder();
   if (newTrade == 2)
   {
      int stop = 1;
   }
}

void DrawLevels()
{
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
}