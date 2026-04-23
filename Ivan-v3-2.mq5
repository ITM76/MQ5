//+------------------------------------------------------------------+
#include <../Experts/Ivan-v33-dashboard.mqh>
#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
CDashboard *dashboard = NULL;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input bool InpFixLots = true;
static input double InpCommission = 3.25; // Commission per lot

input group "Time Settings";
input int InpStartHour = 03;         // Start hour for trading
input int InpEndHour = 22;           // End hour for trading
input bool InpUseTimeFilter = false; // Use time filter for trading

input group "Money Management Settings";
input double InpDayProfit = 50000.0;

input group "Trading Settings";
static input int MinCloseProfit = 20; // Minimum profit to close a position
static input int MinPullBack = 20;    // Minimum pullback in points to consider a trade
static input int MaxTradeLoss = -20;  // Maximum loss in points before stopping trading

//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
double tradingLots = 0.1;
MqlTick currentTick, previousTick;
double dayProfit = 0;
double totalProfit = 0;
double stopProfit = 0;
datetime lastKnownDay = 0;    // Variable to track the last known day
bool isTradingAllowed = true; // Flag to control trading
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
double sellPositionPrice = 0;
double costToZero = 0;
double recoveryPoint = 0;

double priceMin = 0;
double priceMax = 0;

double highestPrice = 0;
double lowestPrice = 0;
double currentBuyPosition = 0.0;
double currentSellPosition = 0.0;

int direction = 0;

int ma8, ma20;
double fastMA8[], fastMA20[];

int stopTicket = 5;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart
   dashboard = new CDashboard(0, 0, 20, 20, 300, 220, clrDarkSlateGray, clrWhite);

   ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   ma20 = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);

   long maxOrders = AccountInfoInteger(ACCOUNT_LIMIT_ORDERS);
   Print("Max allowed orders: ", maxOrders);

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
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

   CalculateLotSize();
   CheckCanITrade();
   GetStatistics();
   GetHighLow();
   if (dashboard != NULL)
   {
      dashboard.UpdateData((int)currentSpreadPoints, tradingLots, dayProfit, recoveryProfit,
                           currentProfit, currentBuyProfitMax, currentSellProfitMax,
                           currentBuyProfitMin, currentSellProfitMin, buyProfit, sellProfit, 0);
   }
   if (currentSpreadPoints >= 10)
   {
      return;
   }
   Trade();

   // Update dashboard
}

void Trade()
{
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      if (currentTick.ask > fastMA8[1] && PipsBetween(fastMA8[1], currentTick.ask) > 30)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.ask) > 3)");
         Print("------------------------------------------------------------------------------------------------");
         OpenOrder("sell");
         GetStatistics();
         costToZero = currentSellProfit;
         currentSellProfitMax = DBL_MIN;
         dayProfit -= InpCommission * tradingLots;
      }
      if (currentTick.bid < fastMA8[1] && PipsBetween(fastMA8[1], currentTick.bid) > 30)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.bid) > 3)");
         Print("------------------------------------------------------------------------------------------------");
         OpenOrder("buy");
         GetStatistics();
         costToZero = currentBuyProfit;
         currentBuyProfitMax = DBL_MIN;
         dayProfit -= InpCommission * tradingLots;
      }
   }

   if ((numberOfBuyPositions > 0 && numberOfSellPositions == 0) || (numberOfSellPositions > 0 && numberOfBuyPositions == 0))
   {
      if (numberOfBuyPositions > 0 && numberOfSellPositions == 0)
      {
         if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20 * tradingLots && currentBuyProfit >= 20 * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20 * lots && currentBuyProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - (InpCommission * tradingLots);
            CloseOrder("buy");
            if (dayProfit < InpDayProfit)
            {
               OpenOrder("sell");
               currentSellProfitMax = DBL_MIN;
               dayProfit -= (InpCommission * tradingLots);
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= MinCloseProfit * tradingLots && highestPrice > currentTick.bid && PipsBetween(highestPrice, currentTick.bid) >= MinPullBack)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >=30 && top > currentTick.bid && MathAbs(PipsBetwing(top,currentTick.bid)) >= 3)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - (InpCommission * tradingLots);
            recoveryProfit = DBL_MIN;
            CloseOrder("buy");
         }

         if (numberOfBuyPositions > 0 && buyPositionPrice > currentTick.ask && PipsBetween(currentTick.ask, buyPositionPrice) >= MinPullBack && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (numberOfBuyPositions > 0 && currentBuyProfit <= -20 * lots && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            OpenOrder("sell");
            currentSellProfitMax = DBL_MIN;
            dayProfit -= (InpCommission * tradingLots);
            recoveryProfit -= (InpCommission * tradingLots) * 2;
         }
         if (recoveryPoint > 0 && recoveryPoint > currentTick.ask && PipsBetween(recoveryPoint, currentTick.ask) >= MinPullBack)
         {
            Print(5);
            recoveryProfit -= MinPullBack * tradingLots;
            OpenOrder("sell");
            dayProfit -= InpCommission * tradingLots;
         }
         if (recoveryPoint > 0 && recoveryPoint < currentTick.ask && highestPrice > currentTick.ask && PipsBetween(lowestPrice, currentTick.ask) >= MinPullBack)
         {
            Print(6);
            recoveryProfit -= MinPullBack * tradingLots;
            OpenOrder("sell");
            dayProfit -= InpCommission * tradingLots;
         }
      }
      if (numberOfSellPositions > 0 && numberOfBuyPositions == 0)
      {
         if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20 * tradingLots && currentSellProfit >= 20 * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20 * lots && currentSellProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - (InpCommission * tradingLots);
            CloseOrder("sell");
            if (dayProfit < InpDayProfit)
            {
               OpenOrder("buy");
               currentBuyProfitMax = DBL_MIN;
               dayProfit -= (InpCommission * tradingLots);
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= MinCloseProfit * tradingLots && lowestPrice < currentTick.ask && PipsBetween(lowestPrice, currentTick.ask) >= MinPullBack)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30 * lots && bottom < currentTick.ask && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - (InpCommission * tradingLots);
            recoveryProfit = DBL_MIN;
            CloseOrder("sell");
         }

         if (numberOfSellPositions > 0 && sellPositionPrice < currentTick.bid && PipsBetween(sellPositionPrice, currentTick.bid) >= MinPullBack && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (numberOfSellPositions > 0 && currentSellProfit <= -20 * lots && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            OpenOrder("buy");
            currentBuyProfitMax = DBL_MIN;
            dayProfit -= (InpCommission * tradingLots);
            recoveryProfit -= (InpCommission * tradingLots) * 2;
         }
         if (recoveryPoint > 0 && recoveryPoint < currentTick.bid && PipsBetween(recoveryPoint, currentTick.bid) >= MinPullBack)
         {
            Print(3);
            recoveryProfit -= MinPullBack * tradingLots;
            OpenOrder("buy");
            dayProfit -= InpCommission * tradingLots;
         }
         if (recoveryPoint > 0 && recoveryPoint > currentTick.bid && lowestPrice < currentTick.bid && PipsBetween(lowestPrice, currentTick.bid) >= MinPullBack)
         {
            Print(4);
            recoveryProfit -= MinPullBack * tradingLots;
            OpenOrder("buy");
            dayProfit -= InpCommission * tradingLots;
         }
      }
   }

   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
   {
      if (buyPositionPrice < currentTick.ask && PipsBetween(buyPositionPrice, currentTick.ask) >= MinPullBack + MinCloseProfit && PipsBetween(currentTick.ask, highestPrice) >= MinPullBack && highestPrice > currentTick.ask)
      {
         Print(1);
         dayProfit += currentBuyProfit - (InpCommission * tradingLots);
         CloseOrder("buy");
         recoveryPoint = currentTick.bid;
      }
      if (sellPositionPrice > currentTick.bid && PipsBetween(sellPositionPrice, currentTick.bid) >= MinPullBack + MinCloseProfit && PipsBetween(currentTick.bid, lowestPrice) >= MinPullBack && lowestPrice > currentTick.bid)
      {
         Print(2);
         dayProfit += currentSellProfit - (InpCommission * tradingLots);
         CloseOrder("sell");
         recoveryPoint = currentTick.ask;
      }
   }
}

void GetHighLow()
{
   if (currentTick.ask > highestPrice)
   {
      highestPrice = currentTick.ask;
      direction = 1;
   }
   if (currentTick.bid < lowestPrice)
   {
      lowestPrice = currentTick.bid;
      direction = -1;
   }
   if (lowestPrice < currentTick.bid && PipsBetween(lowestPrice, currentTick.bid) >= MinPullBack && direction == -1)
   {
      direction = 1;
      highestPrice = DBL_MIN;
   }

   if (highestPrice > currentTick.ask && PipsBetween(highestPrice, currentTick.ask) >= MinPullBack && direction == 1)
   {
      direction = -1;
      lowestPrice = DBL_MAX;
   }

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, 10);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);
   if (lowestPrice != DBL_MAX)
   {
      ObjectDelete(NULL, "newBottom");
      ObjectCreate(NULL, "newBottom", OBJ_TREND, 0, time1, lowestPrice, time2, lowestPrice);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_COLOR, clrGreen);
   }
   if (highestPrice != DBL_MIN)
   {
      ObjectDelete(NULL, "newTop");
      ObjectCreate(NULL, "newTop", OBJ_TREND, 0, time1, highestPrice, time2, highestPrice);
      ObjectSetInteger(NULL, "newTop", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newTop", OBJPROP_COLOR, clrGreen);
   }

   if (numberOfBuyPositions > 0 || numberOfSellPositions > 0)
   {
      double lineProfitPosition = 0;
      double lineLossPosition = 0;

      if (numberOfBuyPositions > 0 && numberOfSellPositions == 0)
      {
         if (recoveryProfit == DBL_MIN)
         {
            lineProfitPosition = buyPositionPrice + ((MathAbs(costToZero) + MinPullBack + MinCloseProfit) * _Point);
            lineLossPosition = buyPositionPrice - (MinPullBack * _Point);
         }
         else
         {
            if (recoveryPoint == 0)
            {
               lineProfitPosition = buyPositionPrice + ((MathAbs(costToZero) + MinPullBack + MathAbs(recoveryProfit)) * _Point);
               lineLossPosition = buyPositionPrice - (MinPullBack * _Point);
            }
            else
            {
               lineProfitPosition = recoveryPoint + (MinPullBack * _Point);
               lineLossPosition = recoveryPoint - (MinCloseProfit * _Point);
            }
         }
      }

      if (numberOfSellPositions > 0 && numberOfBuyPositions == 0)
      {
         if (recoveryProfit == DBL_MIN)
         {
            lineProfitPosition = sellPositionPrice - ((MathAbs(costToZero) + MinPullBack + MinCloseProfit + MathAbs(recoveryProfit)) * _Point);
            lineLossPosition = sellPositionPrice + (MinPullBack * _Point);
         }
         else
         {
            if (recoveryPoint == 0)
            {
               lineProfitPosition = sellPositionPrice - ((MathAbs(costToZero) + MinPullBack + MinCloseProfit) * _Point);
               lineLossPosition = sellPositionPrice + (MinPullBack * _Point);
            }
            else
            {
               lineProfitPosition = recoveryPoint - (MinPullBack * _Point);
               lineLossPosition = recoveryPoint + (MinCloseProfit * _Point);
            }
         }
      }

      ObjectDelete(NULL, "profit");
      ObjectDelete(NULL, "loss");
      ObjectCreate(NULL, "profit", OBJ_TREND, 0, time1, lineProfitPosition, time2, lineProfitPosition);
      ObjectSetInteger(NULL, "profit", OBJPROP_WIDTH, 1);
      ObjectSetInteger(NULL, "profit", OBJPROP_COLOR, clrYellow);
      if (lineLossPosition != 0)
      {
         ObjectCreate(NULL, "loss", OBJ_TREND, 0, time1, lineLossPosition, time2, lineLossPosition);
         ObjectSetInteger(NULL, "loss", OBJPROP_WIDTH, 1);
         ObjectSetInteger(NULL, "loss", OBJPROP_COLOR, clrRed);
      }
   }
}

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return MathAbs(round(pipsDifference));
}

void CloseOrder(string tradeType)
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

void OpenOrder(string tradeType)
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
   ulong newTrade = trade.ResultOrder();
   if (newTrade == stopTicket)
   {
      int stop = 1;
   }
}

void GetStatistics()
{

   currentBuyProfit = 0;
   currentSellProfit = 0;
   numberOfBuyPositions = 0;
   numberOfSellPositions = 0;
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
}

void CheckCanITrade()
{
   if (IsNewDay())
   {
      // dayProfit = 0; // Reset daily profit at the start of a new day
   }
   // Check if the day profit limit is reached
   if (dayProfit >= InpDayProfit)
   {
      isTradingAllowed = false; // Disable trading if the profit limit is reached
      Print("Day profit limit reached. No trading allowed.");
      return;
   }
   MqlDateTime BrokerTime;
   TimeCurrent(BrokerTime); // Get current broker time
   isTradingAllowed = (BrokerTime.hour >= InpStartHour && BrokerTime.hour <= InpEndHour);
   if (!InpUseTimeFilter)
   {
      isTradingAllowed = true; // If time filter is not used, allow trading
   }
}

void CalculateLotSize()
{
   if (InpFixLots)
   {
      tradingLots = InpLots;
      return;
   }
   double lotSize = InpLots;
   double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double oneThird = MathFloor((((accountBalance / 1000.0) / 3.0) * 2) * 10.0) / 10.0;
   // You can use accountBalance or accountEquity as needed, for example:
   tradingLots = oneThird > 1 ? 1 : oneThird; // Example: limit lot size based on equity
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
