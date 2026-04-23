//+------------------------------------------------------------------+
//|                                       DualGridStrategy_MT5.mq5   |
//|                                      Adapted from ForexStrategiesWork |
//|                                                                  |
//| This EA adapts the Hedging Dual Grid Strategy for MT5's netting |
//| system. It manages a single net position based on dual grid      |
//| principles and the average price formula from the article.       |
//+------------------------------------------------------------------+

#property copyright "Your Name"
#property link "https://www.example.com"
#property version "1.00"

#include <Trade/Trade.mqh>

//--- Input Parameters
input double GridLegPips = 25;    // Grid Leg Size (pips)
input double TakeProfitPips = 50; // Take Profit per leg (pips)
input double StopLossPips = 40;   // Stop Loss per leg (pips)
input double LotSize = 0.01;      // Fixed lot size for each leg
input int MaxGridLevels = 10;     // Maximum grid levels to maintain
input bool UseHardStop = true;    // Use a hard stop loss for the whole grid?
input int HardStopPips = 200;     // Hard stop loss in pips from initial price
input int MagicNumber = 456789;   // Unique EA identifier
input string OrderComment = "DualGrid";

//--- Global Variables
CTrade m_trade;
double m_gridStep;
double m_initialPrice;
double m_currentAvgPriceBuy;  // Calculated average for simulated "buy side"
double m_currentAvgPriceSell; // Calculated average for simulated "sell side"
double m_totalLotsBuy;        // Total lots on simulated buy side
double m_totalLotsSell;       // Total lots on simulated sell side
int m_currentLevel;
datetime m_lastBarTime;
bool m_isActive;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   m_trade.SetExpertMagicNumber(MagicNumber);
   m_gridStep = GridLegPips * _Point;
   m_isActive = false;
   m_currentLevel = 0;
   ResetAverages();
   m_lastBarTime = TimeCurrent();
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Reset average price variables                                   |
//+------------------------------------------------------------------+
void ResetAverages()
{
   m_currentAvgPriceBuy = 0;
   m_currentAvgPriceSell = 0;
   m_totalLotsBuy = 0;
   m_totalLotsSell = 0;
}

//+------------------------------------------------------------------+
//| Update averages using the article's formula concept             |
//| Avgn+1 =( Lotsn x Avgn + Price x (Lotsn+1 - Lotsn)) / Lotsn+1   |
//+------------------------------------------------------------------+
void UpdateAverage(bool isBuy, double price, double newLots)
{
   if (isBuy)
   {
      double oldLots = m_totalLotsBuy;
      double oldAvg = m_currentAvgPriceBuy;
      double totalValue = oldAvg * oldLots + price * (newLots - oldLots);
      m_totalLotsBuy = newLots;
      m_currentAvgPriceBuy = (m_totalLotsBuy > 0) ? totalValue / m_totalLotsBuy : 0;
   }
   else
   {
      double oldLots = m_totalLotsSell;
      double oldAvg = m_currentAvgPriceSell;
      double totalValue = oldAvg * oldLots + price * (newLots - oldLots);
      m_totalLotsSell = newLots;
      m_currentAvgPriceSell = (m_totalLotsSell > 0) ? totalValue / m_totalLotsSell : 0;
   }
}

//+------------------------------------------------------------------+
//| Check if we have a position from this EA                        |
//+------------------------------------------------------------------+
bool HasOurPosition()
{
   if (PositionSelect(_Symbol))
      return (PositionGetInteger(POSITION_MAGIC) == MagicNumber);
   return false;
}

//+------------------------------------------------------------------+
//| Close the entire grid position                                   |
//+------------------------------------------------------------------+
void CloseGrid()
{
   if (HasOurPosition())
      m_trade.PositionClose(_Symbol);
   ResetAverages();
   m_currentLevel = 0;
   m_isActive = false;
}

//+------------------------------------------------------------------+
//| Main logic on new bar                                            |
//+------------------------------------------------------------------+
void OnTick()
{
   // Process only on new bar
   datetime currentTime = TimeCurrent();
   if (currentTime == m_lastBarTime)
      return;
   m_lastBarTime = currentTime;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // --- Initialize the grid if not active ---
   if (!m_isActive)
   {
      // Open initial dual order (simulate by opening a buy and sell at same price)
      // In MT5 netting, this will result in a net zero position if both are filled.
      // We'll attempt to open both. The second may hedge or reduce the first.
      m_trade.Buy(LotSize, _Symbol, ask, 0, 0, OrderComment + "_InitBuy");
      m_trade.Sell(LotSize, _Symbol, bid, 0, 0, OrderComment + "_InitSell");

      m_initialPrice = (bid + ask) / 2;
      m_currentLevel = 0;
      m_isActive = true;

      // Initialize averages (simplified: assume they are filled at current price)
      m_currentAvgPriceBuy = ask;
      m_currentAvgPriceSell = bid;
      m_totalLotsBuy = LotSize;
      m_totalLotsSell = LotSize;
      return;
   }

   // --- Check Hard Stop Loss ---
   if (UseHardStop)
   {
      double currentMid = (bid + ask) / 2;
      if (MathAbs(currentMid - m_initialPrice) >= HardStopPips * _Point)
      {
         CloseGrid();
         Print("Hard stop hit. Grid closed.");
         return;
      }
   }

   // --- Manage Grid Levels ---
   // Calculate how many grid legs price has moved from initial price
   double currentMid = (bid + ask) / 2;
   int currentLeg = (int)MathRound((currentMid - m_initialPrice) / m_gridStep);

   // If we've moved to a new level, execute the strategy
   if (MathAbs(currentLeg) > m_currentLevel && MathAbs(currentLeg) <= MaxGridLevels)
   {
      // Price moved to a new grid level
      if (currentLeg > 0) // Price moved UP
      {
         // According to strategy: close the profitable buy? Or add? Article says: "cash-in the positive trade and keep open the losing trade".
         // Here we simulate by adjusting our averages and potentially taking profit on the "buy side" simulation.
         // For simplicity in this adaptation, we will add a new sell order at this higher level (averaging up on shorts)
         // and close the corresponding buy simulation profit.
         double newPrice = m_initialPrice + currentLeg * m_gridStep;

         // Take profit on the buy leg that reached TP (simulated)
         double buyProfitPips = (newPrice - m_currentAvgPriceBuy) / _Point;
         if (buyProfitPips >= TakeProfitPips && m_totalLotsBuy > 0)
         {
            // Reduce buy lots (simulate closing that leg)
            double lotsToClose = LotSize; // Close one leg's worth
            double newLotsBuy = m_totalLotsBuy - lotsToClose;
            UpdateAverage(true, newPrice, newLotsBuy); // Update average after reduction
            Print("Simulated Buy TP at level ", currentLeg);
         }

         // Add a new sell order at this level (as per adding to the losing side)
         if (m_totalLotsSell + LotSize <= MaxGridLevels * LotSize)
         {
            m_trade.Sell(LotSize, _Symbol, newPrice, 0, 0, OrderComment + "_SellLevel" + (string)currentLeg);
            double newLotsSell = m_totalLotsSell + LotSize;
            UpdateAverage(false, newPrice, newLotsSell);
         }
      }
      else // Price moved DOWN (currentLeg < 0)
      {
         double newPrice = m_initialPrice + currentLeg * m_gridStep;

         // Take profit on the sell leg (simulated)
         double sellProfitPips = (m_currentAvgPriceSell - newPrice) / _Point;
         if (sellProfitPips >= TakeProfitPips && m_totalLotsSell > 0)
         {
            double lotsToClose = LotSize;
            double newLotsSell = m_totalLotsSell - lotsToClose;
            UpdateAverage(false, newPrice, newLotsSell);
            Print("Simulated Sell TP at level ", currentLeg);
         }

         // Add a new buy order at this lower level
         if (m_totalLotsBuy + LotSize <= MaxGridLevels * LotSize)
         {
            m_trade.Buy(LotSize, _Symbol, newPrice, 0, 0, OrderComment + "_BuyLevel" + (string)MathAbs(currentLeg));
            double newLotsBuy = m_totalLotsBuy + LotSize;
            UpdateAverage(true, newPrice, newLotsBuy);
         }
      }

      m_currentLevel = MathAbs(currentLeg);
   }

   // --- Check for overall profit target (optional, not in original rules but good practice) ---
   // Could calculate total profit of all simulated legs and close if positive overall.
}
//+------------------------------------------------------------------+