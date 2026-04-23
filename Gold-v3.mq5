//+------------------------------------------------------------------+
//|                                                      Gold-v3.mq5 |
//|                                         Copyright 2026, YourName |
//|                                                 https://mql5.com |
//| 20.02.2026 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://mql5.com"
#property version "1.00"

//--- Includes (only those actually used)
#include <Arrays/ArrayDouble.mqh>
#include <Trade/Trade.mqh>

input int MomentumPeriod = 3;         // Ultra-fast signals
input double MomentumThreshold = 0.1; // Very sensitive threshold
input double InpLots = 0.01;          // Small lot size
input double InpCommission = 0.03;    // Commission per lot
input int MagicNumber = 12345;        // Unique identifier for trades
input int MaxHoldTime = 80;           // Max hold time in seconds
input double MinProfit = 0.6;         // Reduced profit target
input double MaxLoss = -0.3;          // Reduced loss limit
input int Slippage = 3;               // Allowed slippage in points
input int MaxSpreadPoints = 10;       // Maximum allowed spread in points
input int StopLossPoints = 20;        // Stop loss in points
input int PointsFromPrice = 10;       // Distance from current price to place pending orders in points
// Trailing stop parameters
input double TrailingStopPoints = 20; // Trailing stop in points
input double TrailingStepPoints = 5;  // Step for trailing in points

input int previousDirectionThreshold = 3; // Threshold for previous direction to trigger trades
input int inlineVolumeThreshold = 60;     // Threshold for inline volume to trigger trades

CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
MqlTick previous_tick;
CArrayDouble priceHistory;
CArrayDouble volumeHistory;
CArrayDouble timeHistory;

double highestPrice = 0;
double lowestPrice = 0;
double highestVolume = 0;
double lowestVolume = 0;
double midOfPrices = 0;
double sumOfVolumes = 0;
double midOfVolumes = 0;
double lastPrice = 0;
double lastVolume = 0;
double averageVolumeMovement = 0;
double spread = 0;
int highestTickTime = 0;
int lowestTickTime = 0;
int midTickTime = 0;
int direction = 0;
int previousDirection = 0;
double inlineVolume = 0;
int previousInlineVolume = 0;

ulong current_time = 0;
ulong last_tick_time = 0;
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

int pendingBuyOrders = 0;
int pendingSellOrders = 0;

double g_recoveryPoint = 0.0;
bool g_recoveryPointSet = false;

long totalBars = 0;
long totalTicks = 0;
double candleValue = 0.0;
double startBuyPrice = 0.0;
double startSellPrice = 0.0;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Clear arrays
   priceHistory.Clear();
   volumeHistory.Clear();

   //--- Initialise previous_tick
   SymbolInfoTick(_Symbol, previous_tick);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   //--- Set magic number for trade object
   trade.SetExpertMagicNumber(StringToInteger(MagicNumber));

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
   totalTicks++;

   current_time = GetMicrosecondCount();
   spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
             SymbolInfoDouble(_Symbol, SYMBOL_BID)) /
            _Point;

   //--- Get current tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }
   if (IsNewBar())
   {
      candleValue = 0.0;
   }

   UpdateMarketData();
   PrepareData();
   dayValue = GetTodayProfit();
   GetStatistics();
   UpdateDayValue();
   ExecuteStrategy6();
   //  ApplyTrailingStop();
   DrawAnalytics();
}

//+------------------------------------------------------------------+
//| Prepare data from history arrays                                 |
//+------------------------------------------------------------------+
void PrepareData()
{
   previousDirection = direction;
   previousInlineVolume = inlineVolume;
   double sumOfPrices = 0;
   double sumOfAbsVolumes = 0;
   double sumofTimes = 0;
   direction = 0;
   inlineVolume = 0;

   highestPrice = 0;
   lowestPrice = 0;
   highestVolume = 0;
   lowestVolume = 0;
   sumOfVolumes = 0;
   lastPrice = 0;
   lastVolume = 0;

   int total = priceHistory.Total();
   if (total < MomentumPeriod)
      return;

   lastPrice = priceHistory.At(total - 1);
   lastVolume = volumeHistory.At(total - 1);

   for (int i = 1; i <= MomentumPeriod; i++)
   {
      double price = priceHistory.At((total - MomentumPeriod - 1) + i);
      double volume = volumeHistory.At((total - MomentumPeriod - 1) + i);

      sumOfPrices += price;
      if (i == 1 || price > highestPrice)
         highestPrice = price;
      if (i == 1 || price < lowestPrice)
         lowestPrice = price;

      if (i == 1 || volume > highestVolume)
         highestVolume = volume;
      if (i == 1 || volume < lowestVolume)
         lowestVolume = volume;

      if (volume > 0)
      {
         if (direction <= 0)
         {
            direction = 0;
            inlineVolume = 0;
         }

         direction += 1;
         inlineVolume += volume;
      }
      else if (volume < 0)
      {
         if (direction >= 0)
         {
            direction = 0;
            inlineVolume = 0;
         }
         direction -= 1;
         inlineVolume += volume;
      }

      sumOfVolumes += volume;
      sumOfAbsVolumes += MathAbs(volume);
      sumofTimes += timeHistory.At(total - i);
   }

   midOfPrices = sumOfPrices / MomentumPeriod;
   midOfVolumes = sumOfVolumes / MomentumPeriod;
   averageVolumeMovement = sumOfAbsVolumes / MomentumPeriod;
   midTickTime = sumofTimes / MomentumPeriod;
}

void ExecuteStrategy6()
{
   if (buyOrders == 0 && sellOrders == 0 && spread > MaxSpreadPoints)
   {
      Print("Spread is too high: ", spread, " points. No trades will be placed.");
      return;
   }
   if (buyOrders == 0 && sellOrders == 0)
   {
      dayValuePrev = dayValue;
      if (direction == 1)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
         startBuyPrice = currentTick.ask;
         startSellPrice = currentTick.bid - spread * _Point - (20 * _Point); // Set initial sell price above the buy price
         ExecuteTrade("sellStop", startSellPrice, InpLots);                  // Place a sell stop order at the initial sell price
         ExecuteTrade("sellStop", startSellPrice, InpLots);                  // Place a sell stop order at the initial sell price
      }
      else if (direction == -1)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
         startSellPrice = currentTick.bid;
         startBuyPrice = currentTick.ask + spread * _Point + (20 * _Point); // Set initial buy price below the sell price
         ExecuteTrade("buyStop", startBuyPrice, InpLots);                   // Place a buy stop order at the initial buy price
         ExecuteTrade("buyStop", startBuyPrice, InpLots);                   // Place a buy stop order at the initial buy price
      }
      return;
   }
   if (currentTick.ask > startBuyPrice && (buyOrders + pendingBuyOrders) * 2 > (sellOrders + pendingSellOrders))
   {

      ExecuteTrade("sellStop", startSellPrice, InpLots); // Place a sell stop order at the initial sell price
      ExecuteTrade("sellStop", startSellPrice, InpLots); // Place a sell stop order at the initial sell price
   }
   if (currentTick.bid < startSellPrice && (sellOrders + pendingSellOrders) * 2 > (buyOrders + pendingBuyOrders))
   {
      ExecuteTrade("buyStop", startBuyPrice, InpLots); // Place a buy stop order at the initial buy price
      ExecuteTrade("buyStop", startBuyPrice, InpLots); // Place a buy stop order at the initial buy price
      ExecuteTrade("buyStop", startBuyPrice, InpLots); // Place a buy stop order at the initial buy price
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      if (buyProfitLast > 0 && currentBuyProfitLastMax > buyProfitLast && currentBuyProfitLastMax - buyProfitLast >= 20 * InpLots)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sellStop");
      }
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      if (sellProfitLast > 0 && currentSellProfitLastMax > sellProfitLast && currentSellProfitLastMax - sellProfitLast >= 20 * InpLots)
      {
         CloseAllOrdersOfType("sell");
         CloseAllOrdersOfType("buyStop");
      }
   }

   if (buyOrders > 0 && sellOrders > 0)
   {
      if (buyProfit + sellProfit >= MinProfit * InpLots)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         CloseAllOrdersOfType("buyStop");
         CloseAllOrdersOfType("sellStop");
      }
   }
}

void ExecuteStrategy5()
{
   if (buyOrders == 0 && sellOrders == 0 && spread > MaxSpreadPoints)
   {
      Print("Spread is too high: ", spread, " points. No trades will be placed.");
      return;
   }
   if (buyOrders == 0 && sellOrders == 0)
   {
      dayValuePrev = dayValue;
      if (direction == 1 && inlineVolume > 100)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
      }
      else if (direction == -1 && inlineVolume < -100)
      {

         ExecuteTrade("buy", currentTick.ask, InpLots);
      }
      return;
   }
   if (buyOrders > 0)
   {
      if (direction == -1)
      {
         CloseAllOrdersOfType("sell");
      }
   }
   if (sellOrders > 0)
   {
      if (direction == 1)
      {
         CloseAllOrdersOfType("sell");
      }
   }
}
void ExecuteStrategy4()
{
   if (((buyOrders == 0 && sellOrders == 0) || (buyOrders > 0 && sellOrders > 0)) && spread > MaxSpreadPoints)
   {
      Print("Spread is too high: ", spread, " points. No trades will be placed.");
      return;
   }
   if (buyOrders == 0 && sellOrders == 0)
   {
      ExecuteTrade("buy", currentTick.ask, InpLots);
      ExecuteTrade("sell", currentTick.bid, InpLots);
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if (direction > 0 && previousDirection < 3 && sumOfVolumes > 400)
      {
         if (buyProfitLast > 0 && sellProfitLast < 0)
         {
            CloseAllOrdersOfType("sell");
         }
         if (buyProfitLast > 0 && sellProfitLast > 0 && buyProfitLast < sellProfitLast)
         {
            CloseAllOrdersOfType("sell");
         }
         if (buyProfitLast > 0 && sellProfitLast > 0 && buyProfitLast > sellProfitLast)
         {
            CloseAllOrdersOfType("buy");
         }
      }
      if (direction < 0 && previousDirection > -4 && sumOfVolumes < -400)
      {
         if (sellProfitLast > 0 && buyProfitLast < 0)
         {
            CloseAllOrdersOfType("buy");
         }
         if (sellProfitLast > 0 && buyProfitLast > 0 && sellProfitLast < buyProfitLast)
         {
            CloseAllOrdersOfType("buy");
         }
         if (sellProfitLast > 0 && buyProfitLast > 0 && sellProfitLast > buyProfitLast)
         {
            CloseAllOrdersOfType("sell");
         }
      }
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      if (direction < 0 && previousDirection > 0 && inlineVolume < -20)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
      }
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      if (direction > 0 && previousDirection < 0 && inlineVolume > 20)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
      }
   }
}

void ExecuteStrategy3()
{
   if (buyOrders == 0 && sellOrders == 0 && spread > MaxSpreadPoints)
   {
      Print("Spread is too high: ", spread, " points. No trades will be placed.");
      return;
   }
   if (buyOrders == 0 && sellOrders == 0)
   {
      dayValuePrev = dayValue;
      if (direction == 1)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
      }
      else if (direction == -1)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
      }
      return;
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      if (buyProfitLast < (20 + spread) * InpLots)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
      }
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      if (sellProfitLast < 20 * InpLots)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {

      if (buyProfitLast > (50 * sellOrders) * InpLots && currentBuyProfitLastMax > buyProfitLast && currentBuyProfitLastMax - buyProfitLast >= 50 * InpLots)
      {
         CloseAllPositiveOrdersOfType("buy");
         if (sellOrders < buyOrders && buyOrders > 15)
         {
            CloseBigestNegativeVolumeOftype("buy");
         }
         ExecuteTrade("sell", currentTick.bid, InpLots);
         ExecuteTrade("buy", currentTick.ask, InpLots);
         return;
      }
      if (sellProfitLast > (50 * buyOrders) * InpLots && currentSellProfitLastMax > sellProfitLast && currentSellProfitLastMax - sellProfitLast >= 50 * InpLots)
      {
         CloseAllPositiveOrdersOfType("sell");

         if (buyOrders < sellOrders && sellOrders > 15)
         {
            CloseBigestNegativeVolumeOftype("sell");
         }
         ExecuteTrade("buy", currentTick.ask, InpLots);
         ExecuteTrade("sell", currentTick.bid, InpLots);
         return;
      }
      if (dayValue - dayValuePrev >= 100 * InpLots)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         return;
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
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY && posProfit - (InpCommission * 2 * InpLots) > 0)
               {
                  trade.PositionClose(ticket);
               }
               else if (orderType == POSITION_TYPE_SELL && posProfit - (InpCommission * 2 * InpLots) > 0)
               {
                  trade.PositionClose(ticket);
               }
            }
         }
      }
   }
}

void CloseBigestNegativeVolumeOftype(string tradeType)
{
   if (tradeType == "buy" || tradeType == "sell")
   {
      int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
      ulong ticketToClose = 0;
      double biggestNegativeVolume = 0;
      for (int i = PositionsTotal() - 1; i >= 0; i--)
      {
         if (posInfo.SelectByIndex(i))
         {
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
            {
               double volume = posInfo.Profit();
               if (volume < biggestNegativeVolume)
               {
                  biggestNegativeVolume = volume;
                  ticketToClose = posInfo.Ticket();
               }
            }
         }
      }
      if (ticketToClose != 0)
      {
         trade.PositionClose(ticketToClose);
      }
   }
}

//+------------------------------------------------------------------+
//| Strategy execution                                               |
//+------------------------------------------------------------------+
void ExecuteStrategy2()
{
   double momentum = CalculateMomentum();
   // More sensitive momentum detection with angle filter
   if (MathAbs(momentum) > MomentumThreshold && (buyOrders + sellOrders < 1))
   {
      if (momentum > 0)
      {
         ExecuteTrade("buy", currentTick.ask, currentTick.ask - StopLossPoints * _Point);
      }
      else
      {
         ExecuteTrade("sell", currentTick.bid, currentTick.bid + StopLossPoints * _Point);
      }
   }
   if (buyOrders + sellOrders == 0 && spread <= MaxSpreadPoints)
   {
      if (direction > 0 && previousDirection < -previousDirectionThreshold && previousInlineVolume < -inlineVolumeThreshold)
      {
         ExecuteTrade("buy", currentTick.ask, currentTick.ask - StopLossPoints * _Point);
         ExecuteTrade("sellStop", currentTick.ask - StopLossPoints * _Point, currentTick.bid + StopLossPoints * _Point);
      }
      else if (direction < 0 && previousDirection > previousDirectionThreshold && previousInlineVolume > inlineVolumeThreshold)
      {
         ExecuteTrade("sell", currentTick.bid, currentTick.bid + StopLossPoints * _Point);
         ExecuteTrade("buyStop", currentTick.bid + StopLossPoints * _Point, currentTick.ask - StopLossPoints * _Point);
      }
   }
}

//+------------------------------------------------------------------+
//| Strategy execution                                               |
//+------------------------------------------------------------------+
void ExecuteStrategy1()
{
   double momentum = CalculateMomentum();
   // More sensitive momentum detection with angle filter
   /*if (MathAbs(momentum) > MomentumThreshold && (buyOrders + sellOrders < 1))
   {
      if (momentum > 0)
      {
         ExecuteTrade("buy", currentTick.ask, currentTick.ask - StopLossPoints * _Point);
      }
      else
      {
         ExecuteTrade("sell", currentTick.bid, currentTick.bid + StopLossPoints * _Point);
      }
   }*/
   if (buyOrders + sellOrders == 0 && spread <= MaxSpreadPoints)
   {
      if (direction >= previousDirectionThreshold && inlineVolume > inlineVolumeThreshold)
      {
         ExecuteTrade("buy", currentTick.ask, InpLots);
         ExecuteTrade("sellStop", currentTick.bid - PointsFromPrice * _Point, InpLots * 2);
      }
      else if (direction <= -previousDirectionThreshold && inlineVolume < -inlineVolumeThreshold)
      {
         ExecuteTrade("sell", currentTick.bid, InpLots);
         ExecuteTrade("buyStop", currentTick.ask + PointsFromPrice * _Point, InpLots * 2);
      }
   }
   if (buyOrders > 0 && sellOrders > 0)
   {
      if (buyProfit + sellProfit >= MinProfit)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
      }
      if (buyOrders + pendingBuyOrders > sellOrders + pendingSellOrders)
      {
         ExecuteTrade("sellStop", currentTick.bid - PointsFromPrice * _Point, InpLots * 3);
      }
      if (sellOrders + pendingSellOrders > buyOrders + pendingBuyOrders)
      {
         ExecuteTrade("buyStop", currentTick.ask + PointsFromPrice * _Point, InpLots * 3);
      }
   }
   if (buyOrders > 0 && sellOrders == 0)
   {
      // Rule 1: Take quick profit (very small)
      // if (buyProfit >= MinProfit)
      if (buyProfit >= MinProfit)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sellStop");
      }

      // Rule 3: Close if held too long (very short time)
   }
   if (sellOrders > 0 && buyOrders == 0)
   {
      // Rule 1: Take quick profit (very small)
      // if (sellProfit >= MinProfit)
      if (sellProfit >= MinProfit)
      {
         CloseAllOrdersOfType("sell");
         CloseAllOrdersOfType("buyStop");
      }

      // Rule 3: Close if held too long (very short time)
   }
}

double CalculateMomentum()
{
   int total = priceHistory.Total();
   if (total < MomentumPeriod)
      return 0;

   double currentPrice = priceHistory.At(total - 1);
   double pastPrice = priceHistory.At(total - MomentumPeriod);

   if (pastPrice == 0)
      return 0;

   return (currentPrice - pastPrice) / pastPrice;
}

//+------------------------------------------------------------------+
//| Strategy execution                                               |
//+------------------------------------------------------------------+
void ExecuteStrategy()
{
   double momentum = CalculateMomentum();
   if (MathAbs(momentum) > MomentumThreshold && (buyOrders + sellOrders < 1))
   {
      ExecuteTrade("buyStop", currentTick.ask + (PointsFromPrice)*_Point, InpLots, currentTick.ask + (PointsFromPrice - StopLossPoints) * _Point);
      ExecuteTrade("sellStop", currentTick.bid - (PointsFromPrice)*_Point, InpLots, currentTick.bid - (PointsFromPrice - StopLossPoints) * _Point);
   }
   /*if (averageVolumeMovement < MomentumThreshold && buyOrders + sellOrders == 0 && pendingBuyOrders + pendingSellOrders == 0)
   {
      if (spread > MaxSpreadPoints)
      {
         Print("Spread is too high: ", spread, " points. No trades will be placed.");
         return;
      }
      ExecuteTrade("buyStop", currentTick.ask + (PointsFromPrice)*_Point, InpLots, currentTick.ask + (PointsFromPrice - StopLossPoints) * _Point);
      ExecuteTrade("sellStop", currentTick.bid - (PointsFromPrice)*_Point, InpLots, currentTick.bid - (PointsFromPrice - StopLossPoints) * _Point);
   }*/
   if (spread > MaxSpreadPoints && buyOrders + sellOrders == 0 && pendingBuyOrders + pendingSellOrders > 0)
   {
      Print("Spread is too high: ", spread, " points. Pending orders will be cancelled.");
      if (pendingBuyOrders > 0)
      {
         CloseAllOrdersOfType("buyStop");
      }
      if (pendingSellOrders > 0)
      {
         CloseAllOrdersOfType("sellStop");
      }
   }
   if (buyOrders + sellOrders > 0)
   {
      if (pendingBuyOrders + pendingSellOrders > 0)
      {
         if (pendingBuyOrders > 0)
         {
            CloseAllOrdersOfType("buyStop");
         }
         if (pendingSellOrders > 0)
         {
            CloseAllOrdersOfType("sellStop");
         }
      }
      if (buyProfit + sellProfit >= MinProfit)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         return;
      }
      if (buyOrders > 0 && pendingSellOrders > 0)
      {
         CloseAllOrdersOfType("sellStop");
      }
      if (sellOrders > 0 && pendingBuyOrders > 0)
      {
         CloseAllOrdersOfType("buyStop");
      }
      if (buyOrders > 0 && buyProfit < -0.3)
      {
         CloseAllOrdersOfType("buy");
         // ExecuteTrade("sell", currentTick.bid - averageVolumeMovement - PointsFromPrice * _Point, currentTick.bid + StopLossPoints * _Point);
      }
      if (sellOrders > 0 && sellProfit < -0.3)
      {
         CloseAllOrdersOfType("sell");
         // ExecuteTrade("buy", currentTick.ask + averageVolumeMovement + PointsFromPrice * _Point, currentTick.ask - StopLossPoints * _Point);
      }
      ApplyTrailingStop();
   }
}

//+------------------------------------------------------------------+
//| Update market data arrays                                        |
//+------------------------------------------------------------------+
void UpdateMarketData()
{
   MqlTick last_tick;
   if (SymbolInfoTick(_Symbol, last_tick))
   {
      double currentPrice = (last_tick.ask + last_tick.bid) / 2;
      double previousPrice = (previous_tick.ask + previous_tick.bid) / 2;
      double currentVolume = (currentPrice - previousPrice) / _Point;
      candleValue += MathAbs(currentVolume);

      priceHistory.Add(currentPrice);
      volumeHistory.Add(currentVolume);
      timeHistory.Add((current_time - last_tick_time) / 1000.0); // Convert to seconds

      // Keep only the last MomentumPeriod elements
      if (priceHistory.Total() > MomentumPeriod)
      {
         priceHistory.Delete(0);
         volumeHistory.Delete(0);
         timeHistory.Delete(0);
      }

      previous_tick = last_tick;
      last_tick_time = current_time;
   }
}

void GetStatistics()
{

   buyProfit = 0;
   sellProfit = 0;
   buyOrders = 0;
   sellOrders = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;
   buyProfitLast = -99999;
   sellProfitLast = -99999;

   int numPositions = PositionsTotal();
   for (int i = numPositions - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         string symbol = posInfo.Symbol();
         if (symbol == _Symbol && posInfo.Magic() == MagicNumber)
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
   // Count pending orders
   for (int i = 0; i < OrdersTotal(); i++)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol && ordInfo.Magic() == MagicNumber)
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
      // Only count closed deals for this symbol, magic, and today
      if (symbol == _Symbol && magic == MagicNumber && closeTime >= dayStart && entryType == DEAL_ENTRY_OUT && (positionType == "BUY" || positionType == "SELL"))
         todayProfit += profit - (InpCommission * 2) * InpLots; // Subtract commission for both opening and closing the position
   }
   return todayProfit;
}

void UpdateDayValue()
{
   dayValue += (buyProfit + sellProfit) - (buyOrders + sellOrders) * InpCommission * InpLots;
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0, double lots = 0.0, double sl = 0.0, double tp = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(lots, _Symbol, currentTick.ask, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", lots, "Tick=", totalTicks, "Bar=", totalBars);
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(lots, _Symbol, currentTick.bid, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", lots, "Tick=", totalTicks, "Bar=", totalBars);
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(lots, price, _Symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", lots, "Tick=", totalTicks, "Bar=", totalBars);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(lots, price, _Symbol, sl, tp))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", lots, "Tick=", totalTicks, "Bar=", totalBars);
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
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == MagicNumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown, "Tick=", totalTicks, "Bar=", totalBars);
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown, "Tick=", totalTicks, "Bar=", totalBars);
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
                (MagicNumber == 0 || ordInfo.Magic() == MagicNumber) &&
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

// Function to apply trailing stop
void ApplyTrailingStop()
{
   // Ensure a position is selected for the current symbol
   if (!PositionSelect(_Symbol))
      return;

   // Get the position ticket (the first and only selected position for this symbol)
   ulong ticket = PositionGetTicket(0);
   if (ticket == 0)
      return;

   // Retrieve current tick data
   MqlTick currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick for ", _Symbol);
      return;
   }

   // Get position properties
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double stopLoss = PositionGetDouble(POSITION_SL);
   double takeProfit = PositionGetDouble(POSITION_TP); // Keep original TP
   long type = PositionGetInteger(POSITION_TYPE);

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   // Adjust for 3/5 digit symbols if needed (point is already correct, but sometimes you want to use _Point)
   // _Point is the current symbol's point, so it's fine.

   // For BUY positions
   if (type == POSITION_TYPE_BUY)
   {
      // Calculate new stop loss price (bid - trailing distance)
      double newStop = currentTick.bid - TrailingStopPoints * point;

      // Check if price has moved in our favor enough to activate trailing
      if ((currentTick.bid - openPrice) > TrailingStopPoints * point)
      {
         // Check if we need to move stop: either no SL yet, or new stop is above old SL by at least step points
         if (stopLoss == 0 || newStop > stopLoss + TrailingStepPoints * point)
         {
            // Modify position: new SL, keep existing TP
            if (trade.PositionModify(ticket, newStop, takeProfit))
               Print("Trailing stop moved for BUY position #", ticket, " to ", newStop);
            else
               Print("Failed to modify BUY position #", ticket, ". Error: ", GetLastError());
         }
      }
   }
   // For SELL positions
   else if (type == POSITION_TYPE_SELL)
   {
      // Calculate new stop loss price (ask + trailing distance)
      double newStop = currentTick.ask + TrailingStopPoints * point;

      if ((openPrice - currentTick.ask) > TrailingStopPoints * point)
      {
         if (stopLoss == 0 || newStop < stopLoss - TrailingStepPoints * point)
         {
            if (trade.PositionModify(ticket, newStop, takeProfit))
               Print("Trailing stop moved for SELL position #", ticket, " to ", newStop);
            else
               Print("Failed to modify SELL position #", ticket, ". Error: ", GetLastError());
         }
      }
   }
}

void DrawAnalytics()
{
   int m_chart_id = 0;
   int m_subwin = 0;
   int m_x = 20;
   int m_y = 20;
   int m_font_size = 12;
   color m_text_color = clrWhite;

   string mySpreadsheetName = "Spreadsheet_" + IntegerToString(m_chart_id) + ".csv";
   int myFileHandle = FileOpen(mySpreadsheetName, FILE_READ | FILE_WRITE | FILE_CSV);
   if (myFileHandle == INVALID_HANDLE)
   {
      Print("Failed to open file: ", mySpreadsheetName);
      return;
   }
   FileSeek(myFileHandle, 0, SEEK_END); // Move to the end of the file for appending
   /*FileWrite(myFileHandle, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), spread, highestPrice, lowestPrice,
             highestVolume, lowestVolume, midOfPrices, sumOfVolumes, midOfVolumes, lastPrice, lastVolume, averageVolumeMovement,
             direction, inlineVolume, previousDirection, previousInlineVolume, candleValue, totalTicks, totalBars);*/
   FileWrite(myFileHandle, TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS), spread,
             lastPrice, (int)lastVolume, direction, (int)inlineVolume, (int)candleValue, totalTicks, totalBars);
   FileClose(myFileHandle);

   string prefix = "Dashboard_" + IntegerToString(m_chart_id) + "_";
   string m_spread_id = prefix + "Spread";
   string m_highestPrice_id = prefix + "HighestPrice";
   string m_lowestPrice_id = prefix + "LowestPrice";
   string m_highestVolume_id = prefix + "HighestVolume";
   string m_lowestVolume_id = prefix + "LowestVolume";
   string m_midOfPrices_id = prefix + "MidOfPrices";
   string m_sumOfVolumes_id = prefix + "SumOfVolumes";
   string m_midOfVolumes_id = prefix + "MidOfVolumes";
   string m_lastPrice_id = prefix + "LastPrice";
   string m_lastVolume_id = prefix + "LastVolume";
   string m_averageVolumeMovement_id = prefix + "AverageVolumeMovement";
   string m_direction_id = prefix + "Direction";
   string m_previousDirection_id = prefix + "PreviousDirection";
   string m_inlineVolume_id = prefix + "InlineVolume";
   string m_previousInlineVolume_id = prefix + "PreviousInlineVolume";
   string m_candleValue_id = prefix + "CandleValue";

   string m_midTickTime_id = prefix + "MidTickTime";
   string m_dayValue_id = prefix + "DayValue";
   string m_dayValuePrev_id = prefix + "DayValuePrev";
   string m_buyProfit_id = prefix + "BuyProfit";
   string m_sellProfit_id = prefix + "SellProfit";
   string m_buyOrders_id = prefix + "BuyOrders";
   string m_sellOrders_id = prefix + "SellOrders";
   string m_currentBuyProfitMax_id = prefix + "CurrentBuyProfitMax";
   string m_currentSellProfitMax_id = prefix + "CurrentSellProfitMax";
   string m_currentBuyProfitMin_id = prefix + "CurrentBuyProfitMin";
   string m_currentSellProfitMin_id = prefix + "CurrentSellProfitMin";
   string m_currentBuyProfitLastMax_id = prefix + "CurrentBuyProfitLastMax";
   string m_currentSellProfitLastMax_id = prefix + "CurrentSellProfitLastMax";
   string m_currentBuyProfitLastMin_id = prefix + "CurrentBuyProfitLastMin";
   string m_currentSellProfitLastMin_id = prefix + "CurrentSellProfitLastMin";
   string m_buyProfitLast_id = prefix + "BuyProfitLast";
   string m_sellProfitLast_id = prefix + "SellProfitLast";

   // Create background
   ObjectCreate(m_chart_id, prefix + "BG", OBJ_RECTANGLE_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XDISTANCE, m_x);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YDISTANCE, m_y);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XSIZE, 650);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YSIZE, 400);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BGCOLOR, clrDarkSlateGray);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_COLOR, clrSilver);

   // Create title
   ObjectCreate(m_chart_id, prefix + "Title", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_YDISTANCE, m_y + 10);
   ObjectSetString(m_chart_id, prefix + "Title", OBJPROP_TEXT, "Trading Dashboard");
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_FONTSIZE, m_font_size + 2);

   // Create data labels
   int y_offset = 40;
   int line_height = 20;

   // Spread
   ObjectCreate(m_chart_id, m_spread_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_spread_id, OBJPROP_TEXT, "Spread: ");

   ObjectCreate(m_chart_id, m_spread_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_spread_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_spread_id + "_Value", OBJPROP_TEXT, DoubleToString(spread, 0) + " points");

   // Highest Price
   ObjectCreate(m_chart_id, m_highestPrice_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_highestPrice_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_highestPrice_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height);
   ObjectSetInteger(m_chart_id, m_highestPrice_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_highestPrice_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_highestPrice_id, OBJPROP_TEXT, "Highest Price: ");

   ObjectCreate(m_chart_id, m_highestPrice_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_highestPrice_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_highestPrice_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height);
   ObjectSetInteger(m_chart_id, m_highestPrice_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_highestPrice_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_highestPrice_id + "_Value", OBJPROP_TEXT, DoubleToString(highestPrice, 2));

   // Lowest Price
   ObjectCreate(m_chart_id, m_lowestPrice_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lowestPrice_id, OBJPROP_TEXT, "Lowest Price: ");

   ObjectCreate(m_chart_id, m_lowestPrice_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lowestPrice_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lowestPrice_id + "_Value", OBJPROP_TEXT, DoubleToString(lowestPrice, 2));

   // Highest Volume
   ObjectCreate(m_chart_id, m_highestVolume_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_highestVolume_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_highestVolume_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_highestVolume_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_highestVolume_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_highestVolume_id, OBJPROP_TEXT, "Highest Volume: ");

   ObjectCreate(m_chart_id, m_highestVolume_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_highestVolume_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_highestVolume_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_highestVolume_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_highestVolume_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_highestVolume_id + "_Value", OBJPROP_TEXT, DoubleToString(highestVolume, 0));

   // Lowest Volume
   ObjectCreate(m_chart_id, m_lowestVolume_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lowestVolume_id, OBJPROP_TEXT, "Lowest Volume: ");

   ObjectCreate(m_chart_id, m_lowestVolume_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lowestVolume_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lowestVolume_id + "_Value", OBJPROP_TEXT, DoubleToString(lowestVolume, 0));

   // Mid of Prices
   ObjectCreate(m_chart_id, m_midOfPrices_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midOfPrices_id, OBJPROP_TEXT, "Mid of Prices: ");

   ObjectCreate(m_chart_id, m_midOfPrices_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midOfPrices_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midOfPrices_id + "_Value", OBJPROP_TEXT, DoubleToString(midOfPrices, 2));

   // Sum of Volumes
   ObjectCreate(m_chart_id, m_sumOfVolumes_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sumOfVolumes_id, OBJPROP_TEXT, "Sum of Volumes: ");

   ObjectCreate(m_chart_id, m_sumOfVolumes_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sumOfVolumes_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sumOfVolumes_id + "_Value", OBJPROP_TEXT, DoubleToString(sumOfVolumes, 0));

   // Mid of Volumes
   ObjectCreate(m_chart_id, m_midOfVolumes_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midOfVolumes_id, OBJPROP_TEXT, "Mid of Volumes: ");

   ObjectCreate(m_chart_id, m_midOfVolumes_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midOfVolumes_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midOfVolumes_id + "_Value", OBJPROP_TEXT, DoubleToString(midOfVolumes, 0));

   // Last Price
   ObjectCreate(m_chart_id, m_lastPrice_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lastPrice_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_lastPrice_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_lastPrice_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lastPrice_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lastPrice_id, OBJPROP_TEXT, "Last Price: ");

   ObjectCreate(m_chart_id, m_lastPrice_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lastPrice_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_lastPrice_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_lastPrice_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lastPrice_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lastPrice_id + "_Value", OBJPROP_TEXT, DoubleToString(lastPrice, 2));

   // Last Volume
   ObjectCreate(m_chart_id, m_lastVolume_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lastVolume_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_lastVolume_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_lastVolume_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lastVolume_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lastVolume_id, OBJPROP_TEXT, "Last Volume: ");

   ObjectCreate(m_chart_id, m_lastVolume_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lastVolume_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_lastVolume_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_lastVolume_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lastVolume_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_lastVolume_id + "_Value", OBJPROP_TEXT, DoubleToString(lastVolume, 0));

   // Average Volume Movement
   ObjectCreate(m_chart_id, m_averageVolumeMovement_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_averageVolumeMovement_id, OBJPROP_TEXT, "Avg Volume Movement: ");

   ObjectCreate(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_averageVolumeMovement_id + "_Value", OBJPROP_TEXT, DoubleToString(averageVolumeMovement, 0));

   // Mid Tick Time
   ObjectCreate(m_chart_id, m_midTickTime_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midTickTime_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_midTickTime_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_midTickTime_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midTickTime_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midTickTime_id, OBJPROP_TEXT, "Mid Tick Time: ");

   ObjectCreate(m_chart_id, m_midTickTime_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_midTickTime_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_midTickTime_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_midTickTime_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_midTickTime_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_midTickTime_id + "_Value", OBJPROP_TEXT, DoubleToString(midTickTime, 2));

   // Direction
   ObjectCreate(m_chart_id, m_direction_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_direction_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_direction_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_direction_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_direction_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_direction_id, OBJPROP_TEXT, "Direction: ");

   ObjectCreate(m_chart_id, m_direction_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_direction_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_direction_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_direction_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_direction_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_direction_id + "_Value", OBJPROP_TEXT, IntegerToString(direction));

   // Inline Volume
   ObjectCreate(m_chart_id, m_inlineVolume_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_inlineVolume_id, OBJPROP_TEXT, "Inline Volume: ");

   ObjectCreate(m_chart_id, m_inlineVolume_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_inlineVolume_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_inlineVolume_id + "_Value", OBJPROP_TEXT, DoubleToString(inlineVolume, 0));

   // Previous Direction
   ObjectCreate(m_chart_id, m_previousDirection_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_previousDirection_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_previousDirection_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_previousDirection_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_previousDirection_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_previousDirection_id, OBJPROP_TEXT, "Previous Direction: ");

   ObjectCreate(m_chart_id, m_previousDirection_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_previousDirection_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_previousDirection_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_previousDirection_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_previousDirection_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_previousDirection_id + "_Value", OBJPROP_TEXT, IntegerToString(previousDirection));

   // previous inline volume
   ObjectCreate(m_chart_id, m_previousInlineVolume_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_previousInlineVolume_id, OBJPROP_TEXT, "Previous Inline Volume: ");

   ObjectCreate(m_chart_id, m_previousInlineVolume_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_previousInlineVolume_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_previousInlineVolume_id + "_Value", OBJPROP_TEXT, DoubleToString(previousInlineVolume, 0));

   // Candle Value
   ObjectCreate(m_chart_id, m_candleValue_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_candleValue_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_candleValue_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 16);
   ObjectSetInteger(m_chart_id, m_candleValue_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_candleValue_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_candleValue_id, OBJPROP_TEXT, "Candle Value: ");

   ObjectCreate(m_chart_id, m_candleValue_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_candleValue_id + "_Value", OBJPROP_XDISTANCE, m_x + 200);
   ObjectSetInteger(m_chart_id, m_candleValue_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 16);
   ObjectSetInteger(m_chart_id, m_candleValue_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_candleValue_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_candleValue_id + "_Value", OBJPROP_TEXT, DoubleToString(candleValue, 2));

   //--------------------------------------------------------------------------------------------------------------------------

   m_x = 300;     // Move to the right for the next column
   y_offset = 40; // Reset y offset for the next column
   // Day Value
   ObjectCreate(m_chart_id, m_dayValue_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValue_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValue_id, OBJPROP_TEXT, "Day Value: ");

   ObjectCreate(m_chart_id, m_dayValue_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 0);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValue_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValue_id + "_Value", OBJPROP_TEXT, DoubleToString(dayValue, 2));

   // Day Value Previous
   ObjectCreate(m_chart_id, m_dayValuePrev_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 1);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValuePrev_id, OBJPROP_TEXT, "Day Value Prev: ");

   ObjectCreate(m_chart_id, m_dayValuePrev_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 1);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_dayValuePrev_id + "_Value", OBJPROP_TEXT, DoubleToString(dayValuePrev == -99999 ? 0 : dayValuePrev, 2));

   // Buy Profit
   ObjectCreate(m_chart_id, m_buyProfit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfit_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfit_id, OBJPROP_TEXT, "Buy Profit: ");

   ObjectCreate(m_chart_id, m_buyProfit_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 2);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfit_id + "_Value", OBJPROP_TEXT, DoubleToString(buyProfit, 2));

   // Sell Profit
   ObjectCreate(m_chart_id, m_sellProfit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfit_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfit_id, OBJPROP_TEXT, "Sell Profit: ");

   ObjectCreate(m_chart_id, m_sellProfit_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 3);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfit_id + "_Value", OBJPROP_TEXT, DoubleToString(sellProfit, 2));

   // Buy Orders
   ObjectCreate(m_chart_id, m_buyOrders_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyOrders_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyOrders_id, OBJPROP_TEXT, "Buy Orders: ");

   ObjectCreate(m_chart_id, m_buyOrders_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 4);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyOrders_id + "_Value", OBJPROP_TEXT, IntegerToString(buyOrders));

   // Sell Orders
   ObjectCreate(m_chart_id, m_sellOrders_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellOrders_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellOrders_id, OBJPROP_TEXT, "Sell Orders: ");

   ObjectCreate(m_chart_id, m_sellOrders_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 5);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellOrders_id + "_Value", OBJPROP_TEXT, IntegerToString(sellOrders));

   // Current Buy Profit Max
   ObjectCreate(m_chart_id, m_currentBuyProfitMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMax_id, OBJPROP_TEXT, "Current Buy Profit Max: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 6);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitMax == -99999 ? 0 : currentBuyProfitMax, 2));

   // Current Sell Profit Max
   ObjectCreate(m_chart_id, m_currentSellProfitMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMax_id, OBJPROP_TEXT, "Current Sell Profit Max: ");

   ObjectCreate(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 7);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitMax == -99999 ? 0 : currentSellProfitMax, 2));

   // Current Buy Profit Min
   ObjectCreate(m_chart_id, m_currentBuyProfitMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMin_id, OBJPROP_TEXT, "Current Buy Profit Min: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 8);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitMin == 99999 ? 0 : currentBuyProfitMin, 2));

   // Current Sell Profit Min
   ObjectCreate(m_chart_id, m_currentSellProfitMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMin_id, OBJPROP_TEXT, "Current Sell Profit Min: ");

   ObjectCreate(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 9);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitMin == 99999 ? 0 : currentSellProfitMin, 2));

   // Current Buy Profit Last
   ObjectCreate(m_chart_id, m_buyProfitLast_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfitLast_id, OBJPROP_TEXT, "Current Buy Profit Last: ");

   ObjectCreate(m_chart_id, m_buyProfitLast_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 10);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_buyProfitLast_id + "_Value", OBJPROP_TEXT, DoubleToString(buyProfitLast == -99999 ? 0 : buyProfitLast, 2));

   // Current Sell Profit Last
   ObjectCreate(m_chart_id, m_sellProfitLast_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfitLast_id, OBJPROP_TEXT, "Current Sell Profit Last: ");

   ObjectCreate(m_chart_id, m_sellProfitLast_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 11);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_sellProfitLast_id + "_Value", OBJPROP_TEXT, DoubleToString(sellProfitLast == -99999 ? 0 : sellProfitLast, 2));

   // Current Buy Profit Max Last
   ObjectCreate(m_chart_id, m_currentBuyProfitLastMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMax_id, OBJPROP_TEXT, "Current Buy Profit Max Last: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 12);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitLastMax == -99999 ? 0 : currentBuyProfitLastMax, 2));

   // Current Sell Profit Max Last
   ObjectCreate(m_chart_id, m_currentSellProfitLastMax_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMax_id, OBJPROP_TEXT, "Current Sell Profit Max Last: ");

   ObjectCreate(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 13);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMax_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitLastMax == -99999 ? 0 : currentSellProfitLastMax, 2));

   // Current Buy Profit Min Last
   ObjectCreate(m_chart_id, m_currentBuyProfitLastMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMin_id, OBJPROP_TEXT, "Current Buy Profit Min Last: ");

   ObjectCreate(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 14);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentBuyProfitLastMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentBuyProfitLastMin == 99999 ? 0 : currentBuyProfitLastMin, 2));

   // Current Sell Profit Min Last
   ObjectCreate(m_chart_id, m_currentSellProfitLastMin_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMin_id, OBJPROP_TEXT, "Current Sell Profit Min Last: ");

   ObjectCreate(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_XDISTANCE, m_x + 220);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_YDISTANCE, m_y + y_offset + line_height * 15);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_FONTSIZE, m_font_size);
   ObjectSetString(m_chart_id, m_currentSellProfitLastMin_id + "_Value", OBJPROP_TEXT, DoubleToString(currentSellProfitLastMin == 99999 ? 0 : currentSellProfitLastMin, 2));
}

bool IsNewBar()
{
   int bars = iBars(_Symbol, PERIOD_CURRENT);
   if (totalBars != bars)
   {
      totalBars = bars;
      return true;
   }
   return false;
}