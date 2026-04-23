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

int ma8, ma20;
double fastMA8[], fastMA20[];

int stopTicket = 7;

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
   if (recoveryProfit == DBL_MIN)
   {
      Trade();
   }
   else
   {
      Recover();
   }

   // Update dashboard
   if (dashboard != NULL)
   {
      dashboard.UpdateData((int)currentSpreadPoints, tradingLots, dayProfit, recoveryProfit,
                           currentProfit, currentBuyProfitMax, currentSellProfitMax,
                           currentBuyProfitMin, currentSellProfitMin, buyProfit, sellProfit, 0);
   }
}

void Trade()
{
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      if (currentSpreadPoints < 100)
      {
         if (fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0]  && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
            Print("------------------------------------------------------------------------------------------------");
            ExecuteTrade("buy");
            GetStatistics();
            buyProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
            buyProfit += currentBuyProfit;
            currentBuyProfitMax = -10000;             // Reset max buy profit
            currentBuyProfitMin = 10000;              // Reset min buy profit
            dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
            return;
         }
         else if (fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
            Print("------------------------------------------------------------------------------------------------");
            ExecuteTrade("sell");
            GetStatistics();
            sellProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
            sellProfit += currentSellProfit;
            currentSellProfitMax = -10000;            // Reset max sell profit
            currentSellProfitMin = 10000;             // Reset min sell profit
            dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
            return;
         }
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0)
   {
      if (currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentBuyProfit - (InpCommission * tradingLots);
         CloseAllOrdersOfType("buy");
         buyProfit = 0; // Reset buy profit after closing
         ExecuteTrade("sell");
         sellProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         currentSellProfitMax = -10000;                 // Reset max sell profit
         currentSellProfitMin = 10000;                  // Reset min sell profit
         dayProfit -= InpCommission * tradingLots;      // Deduct commission from day profit
         return;
      }
      if (currentBuyProfit <= MaxTradeLoss * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfit <= MaxTradeLoss * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         currentSellProfitMax = -10000; // Reset max sell profit
         currentSellProfitMin = 10000;  // Reset min sell profit
         ExecuteTrade("sell");
         GetStatistics();
         sellProfit -= InpCommission * tradingLots * 2;
         sellProfit += currentSellProfit;
         dayProfit -= InpCommission * tradingLots;            // Deduct commission from day profit
         recoveryProfit = currentBuyProfit;                   // Set recovery profit to current buy profit
         recoveryProfit += sellProfit;                        // Add sell profit to recovery profit
         recoveryProfit -= (InpCommission * tradingLots) * 2; // Deduct commission from recovery profit
         return;
      }
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0)
   {
      if (currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentSellProfit - (InpCommission * tradingLots);
         CloseAllOrdersOfType("sell");
         sellProfit = 0; // Reset sell profit after closing
         ExecuteTrade("buy");
         buyProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         currentBuyProfitMax = -10000;                 // Reset max buy profit
         currentBuyProfitMin = 10000;                  // Reset min buy profit
         dayProfit -= InpCommission * tradingLots;     // Deduct commission from day profit
         return;
      }
      if (currentSellProfit <= MaxTradeLoss * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfit <= MaxTradeLoss * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         currentBuyProfitMax = -10000; // Reset max buy profit
         currentBuyProfitMin = 10000;  // Reset min buy profit
         ExecuteTrade("buy");
         GetStatistics();
         buyProfit -= InpCommission * tradingLots * 2;
         buyProfit += currentBuyProfit;
         dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
         recoveryProfit = currentSellProfit;       // Set recovery profit to current sell profit
         recoveryProfit += buyProfit;
         recoveryProfit -= (InpCommission * tradingLots) * 2; // Deduct commission from recovery profit
         return;
      }
   }
}

void Recover()
{
   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0)
   {
      if (currentBuyProfit < 0 && currentSellProfit < 0)
      {
         if (PipsBetween(buyPositionPrice, sellPositionPrice) >= 12)
         {
            if (currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && PipsBetween(buyPositionPrice, currentTick.ask) >= 5)
            {
               dayProfit += currentSellProfit;
               CloseAllOrdersOfType("sell");
               GetStatistics();
               recoveryProfitPoint = currentBuyProfit;
               currentBuyProfitMax = -10000;
               currentSellProfitMax = -10000;
               currentBuyProfitMin = 10000;
               currentSellProfitMin = 10000;
               sellProfit = 0;
               return;
            }
            if (currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && PipsBetween(sellPositionPrice, currentTick.bid) >= 5)
            {
               dayProfit += currentBuyProfit;
               CloseAllOrdersOfType("buy");
               GetStatistics();
               recoveryProfitPoint = currentSellProfit;
               currentSellProfitMax = -10000;
               currentBuyProfitMax = -10000;
               currentBuyProfitMin = 10000;
               currentSellProfitMin = 10000;
               buyProfit = 0;
               return;
            }
            if (currentSellProfitMin > currentSellProfit && MathAbs(currentSellProfitMin) - MathAbs(currentSellProfit) >= MinPullBack * tradingLots)
            {
               dayProfit += currentSellProfit;
               CloseAllOrdersOfType("sell");
               GetStatistics();
               recoveryProfitPoint = currentBuyProfit;
               currentBuyProfitMax = -10000;
               currentSellProfitMax = -10000;
               currentBuyProfitMin = 10000;
               currentSellProfitMin = 10000;
               sellProfit = 0;
               return;
            }
            if (currentBuyProfitMin > currentBuyProfit && MathAbs(currentBuyProfitMin) - MathAbs(currentBuyProfit) >= MinPullBack * tradingLots)
            {
               dayProfit += currentBuyProfit;
               CloseAllOrdersOfType("buy");
               GetStatistics();
               recoveryProfitPoint = currentSellProfit;
               currentSellProfitMax = -10000;
               currentBuyProfitMax = -10000;
               currentBuyProfitMin = 10000;
               currentSellProfitMin = 10000;
               buyProfit = 0;
               return;
            }
         }
      }
      if (currentBuyProfit > 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell > 0 && currentBuyProfit > 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentBuyProfit - (InpCommission * tradingLots); // Add profit and deduct commission from day profit
         CloseAllOrdersOfType("buy");
         buyProfit = 0; // Reset buy profit after closing
         GetStatistics();
         recoveryProfitPoint = currentSellProfit; // Set recovery profit point to current sell profit plus commission
         currentSellProfitMax = -10000;           // Reset max sell profit
         currentSellProfitMin = 10000;            // Reset min sell profit
         return;
      }
      if (currentSellProfit > 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell > 0 && currentSellProfit > 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentSellProfit - (InpCommission * tradingLots); // Add profit and deduct commission from day profit
         CloseAllOrdersOfType("sell");
         sellProfit = 0; // Reset sell profit after closing
         GetStatistics();
         recoveryProfitPoint = currentBuyProfit;
         currentBuyProfitMax = -10000; // Reset max buy profit
         currentBuyProfitMin = 10000;  // Reset min buy profit
         return;
      }
   }
   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0)
   {
      if (recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MinPullBack * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell == 0 && recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentProfit) >= MinPullBack * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         recoveryProfit -= MathAbs(recoveryProfitPoint - currentBuyProfit);
         buyProfit -= MathAbs(recoveryProfitPoint - currentBuyProfit);
         ExecuteTrade("sell");
         GetStatistics();
         sellProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         sellProfit += currentSellProfit;
         recoveryProfit += sellProfit;             // Add sell profit to recovery profit
         currentSellProfitMax = -10000;            // Reset max sell profit
         currentSellProfitMin = 10000;             // Reset min sell profit
         dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
         return;
      }

      if (currentBuyProfitMax > currentProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MathAbs(buyProfit) && recoveryProfitPoint < currentBuyProfit)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > currentProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MathAbs(buyProfit) && recoveryProfitPoint < currentBuyProfit)");
         Print("------------------------------------------------------------------------------------------------");
         recoveryProfit += MathAbs(recoveryProfitPoint - currentBuyProfit);
         buyProfit += MathAbs(recoveryProfitPoint - currentBuyProfit);
         ExecuteTrade("sell");
         GetStatistics();
         sellProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         sellProfit += currentSellProfit;
         recoveryProfit += sellProfit;             // Add sell profit to recovery profit
         currentSellProfitMax = -10000;            // Reset max sell profit
         currentSellProfitMin = 10000;             // Reset min sell profit
         dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
         if (recoveryProfit >= MinCloseProfit * tradingLots)
         {
            CloseAllOrdersOfType("buy");
            buyProfit = 0;
            dayProfit += currentBuyProfit - (InpCommission * tradingLots); // Add profit and deduct commission from day profit
            recoveryProfit = DBL_MIN;                                      // Reset recovery profit after closing
         }
         return;
      }
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0)
   {
      if (recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentSellProfit) >= MinPullBack * tradingLots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntSell > 0 && cntBuy == 0 && recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentProfit) >= MinPullBack * tradingLots)");
         Print("------------------------------------------------------------------------------------------------");
         recoveryProfit -= MathAbs(recoveryProfitPoint - currentSellProfit);
         sellProfit -= MathAbs(recoveryProfitPoint - currentSellProfit);
         ExecuteTrade("buy");
         GetStatistics();
         buyProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         buyProfit += currentBuyProfit;
         recoveryProfit += buyProfit;              // Add buy profit to recovery profit
         currentBuyProfitMax = -10000;             // Reset max buy profit
         currentBuyProfitMin = 10000;              // Reset min buy profit
         dayProfit -= InpCommission * tradingLots; // Deduct commission from day profit
         return;
      }
      if (currentSellProfitMax > currentProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentSellProfit) >= MathAbs(sellProfit) && recoveryProfitPoint < currentSellProfit)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfitMax > currentProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentSellProfit) >= MathAbs(sellProfit) && recoveryProfitPoint < currentSellProfit)");
         Print("------------------------------------------------------------------------------------------------");
         recoveryProfit += MathAbs(recoveryProfitPoint - currentSellProfit);
         sellProfit += MathAbs(recoveryProfitPoint - currentSellProfit);
         ExecuteTrade("buy");
         buyProfit += currentBuyProfit;
         buyProfit -= InpCommission * tradingLots * 2; // Deduct commission from day profit
         recoveryProfit += buyProfit;                  // Add buy profit to recovery profit
         currentBuyProfitMax = -10000;                 // Reset max buy profit
         currentBuyProfitMin = 10000;                  // Reset min buy profit
         dayProfit -= InpCommission * tradingLots;     // Deduct commission from day profit
         if (recoveryProfit >= MinCloseProfit * tradingLots)
         {
            CloseAllOrdersOfType("sell");
            sellProfit = 0;
            dayProfit += currentSellProfit - (InpCommission * tradingLots); // Add profit and deduct commission from day profit
            recoveryProfit = DBL_MIN;                                       // Reset recovery profit after closing
         }
         return;
      }
   }
}

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference * 0.1);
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

void ExecuteTrade(string tradeType)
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
