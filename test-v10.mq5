//+------------------------------------------------------------------+
//|                                          MomentumHFT_Hedging.mq5 |
//|                        Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link "https://www.mql5.com"
#property version "1.00"

#include <Trade\Trade.mqh>

//--- Input Parameters
input double LotSize = 0.01;          // Trade lot size
input int MomentumPeriod = 3;         // Number of ticks to measure momentum
input double BuyThreshold = 0.0002;   // Minimum momentum for buy (20 pips)
input double SellThreshold = -0.0002; // Minimum momentum for sell (-20 pips)
input int MaxHoldTime = 10;           // Maximum hold time in seconds
input int MaxTradesPerSide = 3;       // Maximum trades per direction
input bool UseTrailingStop = true;    // Use trailing stop
input double TrailingStopPips = 5;    // Trailing stop in pips
input double TakeProfitPips = 8;      // Take profit in pips
input double StopLossPips = 15;       // Stop loss in pips
input int SpreadLimit = 30;           // Maximum allowed spread in points
input bool EnableHedging = true;      // Enable hedging capability
input ulong MagicNumber = 12345;      // Magic number for EA identification

//--- Global Variables
double tickPrices[];
datetime tickTimestamps[];
int tickCount = 0;
int buyTradeCount = 0;
int sellTradeCount = 0;
datetime lastTradeTime = 0;
CTrade trade;
MqlTick lastTick;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize arrays
   ArrayResize(tickPrices, MomentumPeriod + 1);
   ArrayResize(tickTimestamps, MomentumPeriod + 1);
   ArrayInitialize(tickPrices, 0.0);
   ArrayInitialize(tickTimestamps, 0);

   // Set trade parameters
   trade.SetExpertMagicNumber(MagicNumber);
   trade.SetDeviationInPoints(10);

   Print("Momentum HFT Hedging EA Started");
   Print("Momentum Period: ", MomentumPeriod, " ticks");
   Print("Buy Threshold: ", BuyThreshold, ", Sell Threshold: ", SellThreshold);

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   Print("Momentum HFT Hedging EA Stopped");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Get current tick data
   if (!SymbolInfoTick(Symbol(), lastTick))
      return;

   // Check if spread is acceptable
   if ((lastTick.ask - lastTick.bid) > SpreadLimit * _Point)
      return;

   // Update tick data
   UpdateTickData();

   // Calculate momentum if we have enough data
   if (tickCount >= MomentumPeriod)
   {
      double momentum = CalculateMomentum();

      // Check trading conditions
      CheckTradingConditions(momentum);
   }

   // Manage open positions
   ManagePositions();

   // Clean up old tick data (keep only last hour of data)
   CleanupTickData();
}

//+------------------------------------------------------------------+
//| Update tick data array                                           |
//+------------------------------------------------------------------+
void UpdateTickData()
{
   // Shift array to make space for new tick
   for (int i = MomentumPeriod; i > 0; i--)
   {
      tickPrices[i] = tickPrices[i - 1];
      tickTimestamps[i] = tickTimestamps[i - 1];
   }

   // Add current tick (use mid price)
   tickPrices[0] = (lastTick.ask + lastTick.bid) / 2.0;
   tickTimestamps[0] = lastTick.time;

   if (tickCount < MomentumPeriod + 1)
      tickCount++;
}

//+------------------------------------------------------------------+
//| Calculate momentum from tick data                                |
//+------------------------------------------------------------------+
double CalculateMomentum()
{
   if (tickCount < MomentumPeriod)
      return 0.0;

   double currentPrice = tickPrices[0];
   double previousPrice = tickPrices[MomentumPeriod];

   // Calculate percentage change
   if (previousPrice == 0)
      return 0.0;

   double momentum = (currentPrice - previousPrice) / previousPrice;

   return momentum;
}

//+------------------------------------------------------------------+
//| Check trading conditions based on momentum                       |
//+------------------------------------------------------------------+
void CheckTradingConditions(double momentum)
{
   // Check if we're in a quiet period after last trade
   if (TimeCurrent() - lastTradeTime < 1) // 1 second cooldown
      return;

   string comment = StringFormat("Momentum: %.5f, Buy Trades: %d, Sell Trades: %d",
                                 momentum, buyTradeCount, sellTradeCount);
   Comment(comment);

   // Update trade counts
   UpdateTradeCounts();

   // Buy signal - strong positive momentum
   if (momentum > BuyThreshold && buyTradeCount < MaxTradesPerSide)
   {
      if (OpenBuyPosition())
      {
         lastTradeTime = TimeCurrent();
         Print("BUY Signal - Momentum: ", momentum, " Time: ", TimeCurrent());
      }
   }

   // Sell signal - strong negative momentum
   if (momentum < SellThreshold && sellTradeCount < MaxTradesPerSide)
   {
      if (OpenSellPosition())
      {
         lastTradeTime = TimeCurrent();
         Print("SELL Signal - Momentum: ", momentum, " Time: ", TimeCurrent());
      }
   }
}

//+------------------------------------------------------------------+
//| Update trade counts                                              |
//+------------------------------------------------------------------+
void UpdateTradeCounts()
{
   buyTradeCount = 0;
   sellTradeCount = 0;

   for (int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == Symbol() &&
          PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      {
         long positionType = PositionGetInteger(POSITION_TYPE);
         if (positionType == POSITION_TYPE_BUY)
            buyTradeCount++;
         else if (positionType == POSITION_TYPE_SELL)
            sellTradeCount++;
      }
   }
}

//+------------------------------------------------------------------+
//| Open buy position                                                |
//+------------------------------------------------------------------+
bool OpenBuyPosition()
{
   double sl = 0.0;
   double tp = 0.0;
   double ask = lastTick.ask;
   double point = SymbolInfoDouble(Symbol(), SYMBOL_POINT);

   if (StopLossPips > 0)
      sl = ask - StopLossPips * 10 * point;
   if (TakeProfitPips > 0)
      tp = ask + TakeProfitPips * 10 * point;

   bool result = trade.Buy(LotSize, Symbol(), ask, sl, tp, "HFT Buy Momentum");

   if (result)
   {
      Print("Buy order opened. Price: ", ask);
   }
   else
   {
      Print("Error opening buy order: ", trade.ResultRetcodeDescription());
   }

   return result;
}

//+------------------------------------------------------------------+
//| Open sell position                                               |
//+------------------------------------------------------------------+
bool OpenSellPosition()
{
   double sl = 0.0;
   double tp = 0.0;
   double bid = lastTick.bid;
   double point = SymbolInfoDouble(Symbol(), SYMBOL_POINT);

   if (StopLossPips > 0)
      sl = bid + StopLossPips * 10 * point;
   if (TakeProfitPips > 0)
      tp = bid - TakeProfitPips * 10 * point;

   bool result = trade.Sell(LotSize, Symbol(), bid, sl, tp, "HFT Sell Momentum");

   if (result)
   {
      Print("Sell order opened. Price: ", bid);
   }
   else
   {
      Print("Error opening sell order: ", trade.ResultRetcodeDescription());
   }

   return result;
}

//+------------------------------------------------------------------+
//| Manage open positions                                            |
//+------------------------------------------------------------------+
void ManagePositions()
{
   double totalProfit = 0.0;

   for (int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == Symbol() &&
          PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      {
         totalProfit += PositionGetDouble(POSITION_PROFIT);

         // Check hold time
         datetime positionTime = (datetime)PositionGetInteger(POSITION_TIME);
         datetime currentTime = TimeCurrent();
         int holdSeconds = (int)(currentTime - positionTime);

         // Force close if held too long
         if (holdSeconds > MaxHoldTime)
         {
            if (trade.PositionClose(ticket))
            {
               Print("Position closed due to time limit. Ticket: ", ticket);
            }
            continue;
         }

         // Apply trailing stop
         if (UseTrailingStop && PositionGetDouble(POSITION_PROFIT) > 0)
         {
            ApplyTrailingStop(ticket);
         }
      }
   }

   // Update trade counts
   UpdateTradeCounts();

   // Hedging logic - close opposite positions if overall profitable
   if (EnableHedging && buyTradeCount > 0 && sellTradeCount > 0 && totalProfit > 2.0)
   {
      CloseMostProfitableOppositePositions();
   }
}

//+------------------------------------------------------------------+
//| Apply trailing stop to position                                  |
//+------------------------------------------------------------------+
void ApplyTrailingStop(ulong ticket)
{
   if (!PositionSelectByTicket(ticket))
      return;

   double newSl = 0.0;
   double currentSl = PositionGetDouble(POSITION_SL);
   double point = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
   long positionType = PositionGetInteger(POSITION_TYPE);
   double currentPrice = 0.0;

   if (positionType == POSITION_TYPE_BUY)
   {
      currentPrice = lastTick.bid;
      newSl = currentPrice - TrailingStopPips * 10 * point;
      if (currentSl == 0 || newSl > currentSl)
      {
         trade.PositionModify(ticket, newSl, PositionGetDouble(POSITION_TP));
      }
   }
   else if (positionType == POSITION_TYPE_SELL)
   {
      currentPrice = lastTick.ask;
      newSl = currentPrice + TrailingStopPips * 10 * point;
      if (currentSl == 0 || newSl < currentSl)
      {
         trade.PositionModify(ticket, newSl, PositionGetDouble(POSITION_TP));
      }
   }
}

//+------------------------------------------------------------------+
//| Close most profitable opposite positions for hedging             |
//+------------------------------------------------------------------+
void CloseMostProfitableOppositePositions()
{
   if (buyTradeCount <= 0 || sellTradeCount <= 0)
      return;

   // Find most profitable buy and sell
   ulong bestBuyTicket = 0;
   ulong bestSellTicket = 0;
   double bestBuyProfit = -999999.0;
   double bestSellProfit = -999999.0;

   for (int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == Symbol() &&
          PositionGetInteger(POSITION_MAGIC) == MagicNumber)
      {
         double profit = PositionGetDouble(POSITION_PROFIT);
         long positionType = PositionGetInteger(POSITION_TYPE);

         if (positionType == POSITION_TYPE_BUY && profit > bestBuyProfit)
         {
            bestBuyProfit = profit;
            bestBuyTicket = ticket;
         }
         else if (positionType == POSITION_TYPE_SELL && profit > bestSellProfit)
         {
            bestSellProfit = profit;
            bestSellTicket = ticket;
         }
      }
   }

   // Close the most profitable positions
   if (bestBuyTicket > 0 && bestBuyProfit > 1.0)
   {
      if (trade.PositionClose(bestBuyTicket))
      {
         Print("Hedging - Closed profitable buy position. Profit: ", bestBuyProfit);
      }
   }

   if (bestSellTicket > 0 && bestSellProfit > 1.0)
   {
      if (trade.PositionClose(bestSellTicket))
      {
         Print("Hedging - Closed profitable sell position. Profit: ", bestSellProfit);
      }
   }
}

//+------------------------------------------------------------------+
//| Clean up old tick data                                           |
//+------------------------------------------------------------------+
void CleanupTickData()
{
   datetime currentTime = TimeCurrent();
   datetime oneHourAgo = currentTime - 3600; // 1 hour ago

   for (int i = tickCount - 1; i >= 0; i--)
   {
      if (tickTimestamps[i] < oneHourAgo)
      {
         // Remove old data point
         for (int j = i; j < tickCount - 1; j++)
         {
            tickPrices[j] = tickPrices[j + 1];
            tickTimestamps[j] = tickTimestamps[j + 1];
         }
         tickCount--;
      }
   }
}