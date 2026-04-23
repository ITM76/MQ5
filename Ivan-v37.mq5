#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpCommission = 3.25;

input group "Trading Settings";
static input int MinCloseProfit = 20; // Minimum profit to close a position
static input int MinPullBack = 20;    // Minimum pullback in points to consider a trade
static input int MaxTradeLoss = -20;  // Maximum loss in points before stopping trading

MqlTick currentTick, previousTick;
double dayProfit = 0;

bool isTradingAllowed = true; // Flag to control trading
double tradingLots = 0;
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

double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

int ma8, ma20;
double fastMA8[], fastMA20[];

int stopTicket = 7;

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

   CheckCanITrade();
   GetStatistics();
   GetTopBottom();
   UpdateStopLosses();
   Trade();

   Comment("Spread: ", IntegerToString(currentSpreadPoints), "\n",
           "Day profit: ", DoubleToString(dayProfit), "\n",
           "Recovery Profit: ", DoubleToString(recoveryProfit != DBL_MIN ? recoveryProfit + currentProfit : 0), "\n",
           "Current buy profit: ", DoubleToString(currentBuyProfit), "\n",
           "Current buy profit Max: ", DoubleToString(currentBuyProfitMax), "\n",
           "Current buy profit Min: ", DoubleToString(currentBuyProfitMin), "\n",
           "Current sell profit: ", DoubleToString(currentSellProfit), "\n",
           "Current sell profit Max: ", DoubleToString(currentSellProfitMax), "\n",
           "Current sell profit Min: ", DoubleToString(currentSellProfitMin), "\n");
}

void CloseAllOrdersOfType(string tradeType)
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

void ExecuteTrade(string tradeType, double price)
{
   if (!isTradingAllowed && recoveryProfit == DBL_MIN)
   {
      Print("Trading is not allowed at this time.");
      return;
   }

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
   if (newTrade == stopTicket)
   {
      int stop = 1;
   }
}

void Trade()
{
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0 && currentSpreadPoints > 10)
   {
      return;
   }
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0 && pendingBuyOrders == 0 && pendingSellOrders == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetween(fastMA8[1], currentTick.ask) > 30)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetween(fastMA8[1], currentTick.ask) > 30)");
         Print("------------------------------------------------------------------------------------------------");
         ExecuteTrade("sell", 0);
         ExecuteTrade("buyStop", currentTick.bid + (MinPullBack * _Point));
         currentSellProfitMax = DBL_MIN;
         return;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetween(fastMA8[1], currentTick.bid) > 30)
      {
         Print("-------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetween(fastMA8[1], currentTick.bid) > 30)");
         Print("-------------------------------------------");
         ExecuteTrade("buy", 0);
         ExecuteTrade("sellStop", currentTick.ask - (MinPullBack * _Point));
         currentBuyProfitMax = DBL_MIN;
         return;
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
   {
      if (currentBuyProfit >= MinCloseProfit && currentBuyProfit < currentBuyProfitMax && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots)
      {
         Print("--------------------------------------------------");
         Print("if (currentBuyProfit >= MinCloseProfit && currentBuyProfit < currentBuyProfitMax && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots)");
         Print("--------------------------------------------------");
         recoveryProfit = currentBuyProfit;
         CloseAllOrdersOfType("buy");
         ExecuteTrade("buyStop", currentTick.bid + (MinPullBack * _Point));
         dayProfit += currentBuyProfit;
         currentSellProfitMax = DBL_MIN;
         currentBuyProfitMax = DBL_MIN;
         currentBuyProfitMin = DBL_MAX;
         sellLastPositionPrice = currentSellProfit;
         return;
      }
      if (currentSellProfit >= MinCloseProfit && currentSellProfit < currentSellProfitMax && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if (currentSellProfit >= MinCloseProfit && currentSellProfit < currentSellProfitMax && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots)");
         Print("---------------------------------------------------");
         recoveryProfit = currentSellProfit;
         CloseAllOrdersOfType("sell");
         ExecuteTrade("sellStop", currentTick.ask - (MinPullBack * _Point));
         dayProfit += currentSellProfit;
         currentBuyProfitMax = DBL_MIN;
         currentSellProfitMax = DBL_MIN;
         currentSellProfitMin = DBL_MAX;
         buyLastPositionPrice = currentBuyProfit;
         return;
      }
      if (buyLastPositionPrice != DBL_MIN && currentBuyProfitMax > currentBuyProfit && MathAbs(MathAbs(currentBuyProfitMax) - MathAbs(currentBuyProfit)) >= MinPullBack * tradingLots && buyLastPositionPrice < currentBuyProfit && MathAbs(buyLastPositionPrice) - MathAbs(currentBuyProfit) >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax) - MathAbs(currentBuyProfit) >= MinPullBack * tradingLots && buyLastPositionPrice < currentBuyProfit && MathAbs(buyLastPositionPrice) - MathAbs(currentBuyProfit) >= MinCloseProfit * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("buy");
         buyLastPositionPrice = DBL_MIN;
         dayProfit += currentBuyProfit;
         recoveryProfit += currentBuyProfit;
         ExecuteTrade("buyStop", currentTick.bid + (MinPullBack * _Point));
         if (recoveryProfit + currentProfit > 0)
         {
            recoveryProfit = DBL_MIN;
         }
         currentBuyProfitMax = DBL_MIN;
         currentBuyProfitMin = DBL_MAX;
         return;
      }
      if (sellLastPositionPrice != DBL_MIN && currentSellProfitMax > currentSellProfit && MathAbs(MathAbs(currentSellProfitMax) - MathAbs(currentSellProfit)) >= MinPullBack * tradingLots && sellLastPositionPrice < currentSellProfit && MathAbs(sellLastPositionPrice) - MathAbs(currentSellProfit) >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax) - MathAbs(currentSellProfit) >= MinPullBack * tradingLots && sellLastPositionPrice < currentSellProfit && MathAbs(sellLastPositionPrice) - MathAbs(currentSellProfit) >= MinCloseProfit * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("sell");
         sellLastPositionPrice = DBL_MIN;
         dayProfit += currentSellProfit;
         recoveryProfit += currentSellProfit;
         ExecuteTrade("sellStop", currentTick.ask - (MinPullBack * _Point));
         if (recoveryProfit + currentProfit > 0)
         {
            recoveryProfit = DBL_MIN;
         }
         currentSellProfitMax = DBL_MIN;
         currentSellProfitMin = DBL_MAX;
         return;
      }
   }
   if (numberOfBuyPositions > 0)
   {
      if (currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots &&
          currentBuyProfit >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("buy");
         ExecuteTrade("buyStop", currentTick.bid + (MinPullBack * _Point));
         dayProfit += currentBuyProfit;
         currentBuyProfitMin = DBL_MAX;
         currentBuyProfitMax = DBL_MIN;
         return;
      }
      if (buyLastPositionPrice != DBL_MIN && currentBuyProfitMax > currentBuyProfit && MathAbs(MathAbs(currentBuyProfitMax) - MathAbs(currentBuyProfit)) >= MinPullBack * tradingLots && buyLastPositionPrice < currentBuyProfit && MathAbs(buyLastPositionPrice) - MathAbs(currentBuyProfit) >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentBuyProfitMax > currentBuyProfit && MathAbs(MathAbs(currentBuyProfitMax) - MathAbs(currentBuyProfit)) >= MinPullBack * tradingLots && buyLastPositionPrice < currentBuyProfit && MathAbs(buyLastPositionPrice) - MathAbs(currentBuyProfit) >= MinCloseProfit * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("buy");
         buyLastPositionPrice = DBL_MIN;
         dayProfit += currentBuyProfit;
         recoveryProfit += currentBuyProfit;
         ExecuteTrade("buyStop", currentTick.bid + (MinPullBack * _Point));
         if (recoveryProfit + currentProfit > 0)
         {
            recoveryProfit = DBL_MIN;
         }
         currentBuyProfitMax = DBL_MIN;
         currentBuyProfitMin = DBL_MAX;
         return;
      }
   }
   if (numberOfSellPositions > 0)
   {
      if (currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots &&
          currentSellProfit >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("sell");
         ExecuteTrade("sellStop", currentTick.ask - (MinPullBack * _Point));
         dayProfit += currentSellProfit;
         currentSellProfitMin = DBL_MAX;
         currentSellProfitMax = DBL_MIN;
         return;
      }
      if (sellLastPositionPrice != DBL_MIN && currentSellProfitMax > currentSellProfit && MathAbs(MathAbs(currentSellProfitMax) - MathAbs(currentSellProfit)) >= MinPullBack * tradingLots && sellLastPositionPrice < currentSellProfit && MathAbs(sellLastPositionPrice) - MathAbs(currentSellProfit) >= MinCloseProfit * tradingLots)
      {
         Print("---------------------------------------------------");
         Print("if(currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax) - MathAbs(currentSellProfit) >= MinPullBack * tradingLots && sellLastPositionPrice < currentSellProfit && MathAbs(sellLastPositionPrice) - MathAbs(currentSellProfit) >= MinCloseProfit * tradingLots)");
         Print("---------------------------------------------------");
         CloseAllOrdersOfType("sell");
         sellLastPositionPrice = DBL_MIN;
         dayProfit += currentSellProfit;
         recoveryProfit += currentSellProfit;
         ExecuteTrade("sellStop", currentTick.ask - (MinPullBack * _Point));
         if (recoveryProfit + currentProfit > 0)
         {
            recoveryProfit = DBL_MIN;
         }
         currentSellProfitMax = DBL_MIN;
         currentSellProfitMin = DBL_MAX;
         return;
      }
   }
}

void UpdateStopLosses()
{
   // This function can be implemented to update stop losses if needed
   if (pendingBuyOrders > 0 && buyStopPositionPrice > currentTick.bid && MathAbs(PipsBetween(currentTick.bid, buyStopPositionPrice)) > 20)
   {

      // Modify the pending BuyStop order here if needed
      for (int i = 0; i < OrdersTotal(); i++)
      {
         if (ordInfo.SelectByIndex(i))
         {
            if (ordInfo.Symbol() == _Symbol &&
                (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber))
            {
               ENUM_ORDER_TYPE orderType = ordInfo.OrderType();
               if (orderType == ORDER_TYPE_BUY_LIMIT || orderType == ORDER_TYPE_BUY_STOP)
               {
                  buyStopPositionPrice = buyStopPositionPrice - (MathAbs(MathAbs(currentTick.bid) - MathAbs(buyStopPositionPrice)) - (20 * _Point));
                  trade.OrderModify(ordInfo.Ticket(), buyStopPositionPrice, 0, 0, 0, 0);
               }
            }
         }
      }
   }
   if (pendingSellOrders > 0 && sellStopPositionPrice < currentTick.ask && MathAbs(PipsBetween(currentTick.ask, sellStopPositionPrice)) > 20)
   {

      // Modify the pending SellStop order here if needed
      for (int i = 0; i < OrdersTotal(); i++)
      {
         if (ordInfo.SelectByIndex(i))
         {
            if (ordInfo.Symbol() == _Symbol &&
                (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber))
            {
               ENUM_ORDER_TYPE orderType = ordInfo.OrderType();
               if (orderType == ORDER_TYPE_SELL_LIMIT || orderType == ORDER_TYPE_SELL_STOP)
               {
                  sellStopPositionPrice = sellStopPositionPrice + (MathAbs(MathAbs(currentTick.ask) - MathAbs(sellStopPositionPrice)) - (20 * _Point));
                  trade.OrderModify(ordInfo.Ticket(), sellStopPositionPrice, 0, 0, 0, 0);
               }
            }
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

void CheckCanITrade()
{
   isTradingAllowed = isTradingAllowed;
}

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return pipsDifference;
}

void GetTopBottom()
{
   if (newBottom < currentTick.bid && MathAbs(PipsBetween(newBottom, currentTick.bid)) >= 30 && direction == -1)
   {
      direction = 1;
      top = newTop;
      newTop = DBL_MIN;
   }

   if (newTop > currentTick.ask && MathAbs(PipsBetween(newTop, currentTick.ask)) >= 30 && direction == 1)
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

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, 20);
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