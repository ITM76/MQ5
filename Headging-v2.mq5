#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpLeverage = 5.0;
static input double InpCommission = 1.4;
static input double InpTakeProfit = 30.0;
static input double InpMinPullbackValue = -20.0;
static input double InpStartHedgingValue = 20.0;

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
   currentSpreadPoints = (int)SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);
   CopyBuffer(ma20, MAIN_LINE, 1, 5, fastMA20);

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }
   GetStatistics();
   Trade();
}

void Trade()
{
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      if (currentSpreadPoints > 10)
      {
         return;
      }
      if (fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0]  && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
         Print("------------------------------------------------------------------------------------------------");
         ExecuteTrade("buy");
         currentSellProfitMax = DBL_MIN;
      }
      else if (fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
         Print("------------------------------------------------------------------------------------------------");
         ExecuteTrade("sell");
         currentBuyProfitMax = DBL_MIN;
      }
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 && recoveryProfit == DBL_MIN)
   {
      if (currentSellProfit <= -20 * InpLots * InpLeverage)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentSellProfit <= -20 * lots * InpLeverage)");
         Print("------------------------------------------------------------------------------------------------");
         currentBuyProfitMax = DBL_MIN;
         ExecuteTrade("buy");
         recoveryProfit -= InpCommission;
      }
      if (currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * InpLots * InpLeverage && currentSellProfit >= 30 * InpLots * InpLeverage)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots * InpLeverage && currentSellProfit >= 30 * lots * InpLeverage)");
         Print("------------------------------------------------------------------------------------------------");
         currentSellProfitMax = DBL_MIN;
         CloseAllOrdersOfType("sell");
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 && recoveryProfit == DBL_MIN)
   {
      if (currentBuyProfit <= -20 * InpLots * InpLeverage)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentBuyProfit <= -20 * lots * InpLeverage)");
         Print("------------------------------------------------------------------------------------------------");
         currentSellProfitMax = DBL_MIN;
         ExecuteTrade("sell");
         recoveryProfit -= InpCommission * 2;
      }
      if (currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * InpLots * InpLeverage && currentBuyProfit >= 30 * InpLots * InpLeverage)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots * InpLeverage && currentBuyProfit >= 30 * lots * InpLeverage)");
         Print("------------------------------------------------------------------------------------------------");
         currentBuyProfitMax = DBL_MIN;
         CloseAllOrdersOfType("buy");
      }
   }
   if (recoveryProfit != DBL_MIN)
   {
      if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
      {
         if (currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * InpLots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots * InpLeverage)");
            Print("------------------------------------------------------------------------------------------------");
            currentBuyProfitMax = DBL_MIN;
            currentSellProfitMax = currentSellProfit;
            recoveryProfit += currentBuyProfit;
            CloseAllOrdersOfType("buy");
         }
         if (currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * InpLots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            currentSellProfitMax = DBL_MIN;
            currentBuyProfitMax = currentBuyProfit;
            recoveryProfit += currentSellProfit;
            CloseAllOrdersOfType("sell");
         }
      }
      if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 && currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= 20 * InpLots * InpLeverage)
      {
         if (recoveryProfit + currentProfit >= 20 * InpLots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(numberOfSellPositions > 0 && numberOfBuyPositions == 0 && currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            currentSellProfitMax = DBL_MIN;
            recoveryProfit = DBL_MIN;
            CloseAllOrdersOfType("sell");
         }
         if (currentSellProfit <= 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit < 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += InpCommission;
            currentBuyProfitMax = DBL_MIN;
            ExecuteTrade("buy");
         }
         if (currentSellProfit > 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit > 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += currentSellProfit;
            CloseAllOrdersOfType("sell");
            currentSellProfitMax = DBL_MIN;
            ExecuteTrade("buy");
            recoveryProfit -= InpCommission;
            currentBuyProfitMax = DBL_MIN;
         }
      }
      if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 && currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= 20 * InpLots * InpLeverage)
      {
         if (recoveryProfit + currentProfit >= 20 * InpLots * InpLeverage)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(numberOfBuyPositions > 0 && numberOfSellPositions == 0 && currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            currentBuyProfitMax = DBL_MIN;
            recoveryProfit = DBL_MIN;
            CloseAllOrdersOfType("buy");
         }
         if (currentBuyProfit <= 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit < 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += InpCommission;
            currentSellProfitMax = DBL_MIN;
            ExecuteTrade("sell");
         }
         if (currentBuyProfit > 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit > 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += currentBuyProfit;
            CloseAllOrdersOfType("buy");
            currentBuyProfitMax = DBL_MIN;
            ExecuteTrade("sell");
            recoveryProfit -= InpCommission;
            currentSellProfitMax = DBL_MIN;
         }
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
   /*if (newTrade == stopTicket)
   {
      int stop = 1;
   }*/
}