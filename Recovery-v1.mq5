#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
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

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart
   return (INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
}

void OnTick()
{
   tradingLots = InpLots;
   currentSpreadPoints = (int)SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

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
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0 && currentSpreadPoints > 10)
   {
      return;
   }
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      ExecuteTrade("sell", 0);
      ExecuteTrade("buyStop", currentTick.bid + (20 * _Point));
      ExecuteTrade("buyStop", currentTick.bid + (20 * _Point));
      return;
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0 && numberOfBuyPositions > numberOfSellPositions && currentProfit - (numberOfBuyPositions + numberOfSellPositions) * InpCommission >= 0)
   {
      CloseAllOrdersOfType("sell");
      sellLastPositionPrice = 0;
      CloseOrdersOfTypeByNumber("buy", numberOfBuyPositions - 1);
      ExecuteTrade("sellStop", buyStopPositionPrice);
      ExecuteTrade("sellStop", buyStopPositionPrice);
      return;
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0 && numberOfSellPositions > numberOfBuyPositions && currentProfit - (numberOfBuyPositions + numberOfSellPositions) * InpCommission >= 0)
   {
      CloseAllOrdersOfType("buy");
      buyLastPositionPrice = 0;
      CloseOrdersOfTypeByNumber("sell", numberOfSellPositions - 1);
      ExecuteTrade("buyStop", sellStopPositionPrice);
      ExecuteTrade("buyStop", sellStopPositionPrice);
      return;
   }
   if (numberOfBuyPositions == 1 && numberOfSellPositions == 0 && PipsBetween(buyPositionPrice, currentTick.bid) >= 20 && currentBuyProfit > 0)
   {
      CloseAllOrdersOfType("buy");
      CloseAllOrdersOfType("sellStop");
      ExecuteTrade("buy", 0);
      ExecuteTrade("sellStop", buyPositionPrice - (20 * _Point));
      ExecuteTrade("sellStop", buyPositionPrice - (20 * _Point));
      return;
   }
   if (numberOfSellPositions == 1 && numberOfBuyPositions == 0 && PipsBetween(currentTick.ask, sellPositionPrice) >= 20 && currentSellProfit > 0)
   {
      CloseAllOrdersOfType("sell");
      CloseAllOrdersOfType("buyStop");
      ExecuteTrade("sell", 0);
      ExecuteTrade("buyStop", sellPositionPrice + (20 * _Point));
      ExecuteTrade("buyStop", sellPositionPrice + (20 * _Point));
      return;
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

void ExecuteTrade(string tradeType, double price)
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