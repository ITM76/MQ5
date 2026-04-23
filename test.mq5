//+------------------------------------------------------------------+
//|                                                  HFT_Expert.mq5  |
//|                        Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link "https://www.mql5.com"
#property version "1.00"

//--- Includes
#include <Arrays/ArrayDouble.mqh>
#include <Trade/Trade.mqh>

//--- Input parameters
input group "=== HFT Strategy Settings ===" input bool EnableMomentum = true; // Enable Momentum Strategy
input int MaxOrdersPerSecond = 10;                                            // Maximum orders per second
input double MaxSpread = 10.0;                                                // Maximum allowed spread

input group "=== Risk Management ===" input double RiskPerTrade = 0.1; // Reduced risk per trade
input double MaxDailyLoss = 10.0;                                      // Increased daily loss limit
input double MaxPositionSize = 0.01;                                   // Reduced position size
input int MaxConcurrentTrades = 3;                                     // Reduced concurrent trades

input group "=== Momentum Parameters ===" input int MomentumPeriod = 2; // Ultra-fast signals
input double MomentumThreshold = 0.00002;                               // Very sensitive threshold
input double Mom_LotSize = 0.01;                                        // Small lot size
input int MaxHoldTime = 80;                                             // Reduced to 10 seconds
input double MinProfit = 0.2;                                           // Reduced profit target
input double MaxLoss = -0.1;                                            // Reduced loss limit

input group "=== Technical Settings ===" input int Slippage = 3; // Allowed slippage in points
input bool UseECNBroker = false;                                 // ECN broker

//--- Global variables
CTrade trade;
CArrayDouble priceHistory;
CArrayDouble volumeHistory;
ulong lastTradeTime = 0;
int orderCount = 0;
double initialEquity = 0;
double dailyBalance = 0;
datetime lastDayChecked = 0;
double lastPrice = 0;
long lastVolume = 0;
int tickCounter = 0;
string lastRejectReason = "";
bool dailyLossLimitReached = false;

double angle8 = 0;
double angle20 = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Initialize trade object
   trade.SetExpertMagicNumber(12345);
   trade.SetDeviationInPoints(Slippage);

   if (UseECNBroker)
   {
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   }
   else
   {
      trade.SetTypeFilling(ORDER_FILLING_RETURN);
   }

   //--- Initialize arrays
   priceHistory.Clear();
   volumeHistory.Clear();

   //--- CRITICAL FIX: Reset equity tracking
   initialEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   dailyBalance = initialEquity; // Start fresh daily balance
   lastDayChecked = TimeCurrent();
   dailyLossLimitReached = false;

   //--- Close all existing positions on start
   CloseAllPositions();

   //--- Set timer for high-frequency updates
   EventSetMillisecondTimer(50);

   // Print("=== HFT EA INITIALIZATION ===");
   // Print("Initial Equity: ", initialEquity);
   // Print("Daily Balance: ", dailyBalance);
   // Print("Momentum Threshold: ", MomentumThreshold, " | Period: ", MomentumPeriod);
   // Print("Max Daily Loss: ", MaxDailyLoss, "% | Max Positions: ", MaxConcurrentTrades);

   // Print("HFT Expert Advisor initialized successfully");
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   // Print("=== HFT EA STATISTICS ===");
   // Print("Total Ticks Processed: ", tickCounter);
   // Print("Total Orders Placed: ", orderCount);
   // Print("Final Equity: ", AccountInfoDouble(ACCOUNT_EQUITY));
   // Print("HFT Expert Advisor deinitialized");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   tickCounter++;

   //--- Check for new day to reset daily balance
   CheckDailyReset();

   //--- Check if daily loss limit reached
   if (dailyLossLimitReached)
   {
      if (tickCounter % 100 == 0)
         // Print("DAILY LOSS LIMIT REACHED - Trading stopped for today");
         return;
   }

   //--- Check trading conditions
   if (!IsTradingAllowed())
   {
      return;
   }

   //--- Update price and volume history
   UpdateMarketData();

   //--- Manage positions FIRST (close old ones before opening new)
   ManagePositions();

   //--- Log strategy conditions occasionally
   if (tickCounter % 30 == 0)
   {
      double currentMomentum = CalculateMomentum();
      int openPositions = GetOpenPositions();
      double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      double dailyPL = (currentEquity - dailyBalance) / dailyBalance * 100;

      // Print("Status | Momentum: ", currentMomentum,
      //       " | Positions: ", openPositions, "/", MaxConcurrentTrades,
      //       " | Daily P&L: ", dailyPL, "%");
   }

   //--- Execute HFT strategies
   if (EnableMomentum)
      ExecuteMomentumStrategy();

   //--- Manage risk
   ManageRisk();
}

//+------------------------------------------------------------------+
//| Check for new day and reset daily balance                       |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
   datetime currentTime = TimeCurrent();
   MqlDateTime currentDate, lastDate;

   TimeToStruct(currentTime, currentDate);
   TimeToStruct(lastDayChecked, lastDate);

   // Check if it's a new day
   if (currentDate.day != lastDate.day ||
       currentDate.mon != lastDate.mon ||
       currentDate.year != lastDate.year)
   {
      // New day - reset daily balance and loss limit
      dailyBalance = AccountInfoDouble(ACCOUNT_EQUITY);
      dailyLossLimitReached = false;
      lastDayChecked = currentTime;

      // Print("=== NEW DAY STARTED ===");
      // Print("New Daily Balance: ", dailyBalance);
      // Print("Daily loss limit reset");
   }
}

//+------------------------------------------------------------------+
//| Timer function for high-frequency updates                        |
//+------------------------------------------------------------------+
void OnTimer()
{
   //--- High-frequency data processing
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
      double currentVolume = (double)last_tick.volume;

      priceHistory.Add(currentPrice);
      volumeHistory.Add(currentVolume);

      lastPrice = currentPrice;
      lastVolume = last_tick.volume;

      // Keep arrays at reasonable size
      if (priceHistory.Total() > 100)
      {
         priceHistory.Delete(0);
         volumeHistory.Delete(0);
      }
   }
}

//+------------------------------------------------------------------+
//| Momentum Strategy                                                |
//+------------------------------------------------------------------+
void ExecuteMomentumStrategy()
{
   if (priceHistory.Total() < MomentumPeriod)
   {
      return;
   }

   // Calculate momentum
   double momentum = CalculateMomentum();

   int openPositions = GetOpenPositions();

   // Check if we have room for new trades
   if (openPositions >= MaxConcurrentTrades)
   {
      return;
   }

   // More sensitive momentum detection
   long volumeChange = GetTickVolume();
   if (MathAbs(momentum) > MomentumThreshold && 100 > volumeChange && volumeChange > 60)
   {
      if (momentum > 0)
      {
         // Positive momentum - buy
         Print("MOMENTUM BUY: ", momentum, " ; Volume: ", volumeChange);
         if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
         {
            // Print("BUY executed");
         }
      }
      else if (momentum < 0)
      {
         // Negative momentum - sell
         Print("MOMENTUM SELL: ", momentum, " ; Volume: ", volumeChange);
         if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
         {
            // Print("SELL executed");
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate price momentum                                         |
//+------------------------------------------------------------------+
double CalculateMomentum()
{
   int total = priceHistory.Total();
   if (total < MomentumPeriod)
      return 0;

   double currentPrice = priceHistory.At(total - 1);
   double pastPrice = priceHistory.At(total - MomentumPeriod - 1);

   if (pastPrice == 0)
      return 0;

   return (currentPrice - pastPrice) / pastPrice;
}

//+------------------------------------------------------------------+
//| Enter market order                                               |
//+------------------------------------------------------------------+
bool EnterMarketOrder(ENUM_ORDER_TYPE orderType, double lotSize)
{
   if (!IsTradingAllowed() || dailyLossLimitReached)
   {
      return false;
   }

   // Check current positions
   if (GetOpenPositions() >= MaxConcurrentTrades)
   {
      return false;
   }

   // Validate and normalize lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if (lotSize < minLot)
      lotSize = minLot;
   if (lotSize > maxLot)
      lotSize = maxLot;
   lotSize = MathRound(lotSize / lotStep) * lotStep;

   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // For HFT, use NO stops initially
   double sl = 0, tp = 0;

   if (trade.PositionOpen(_Symbol, orderType, lotSize, 0, sl, tp))
   {
      lastTradeTime = GetTickCount();
      orderCount++;
      return true;
   }
   else
   {
      // Print("Order failed: ", trade.ResultRetcodeDescription());
      return false;
   }
}

//+------------------------------------------------------------------+
//| Manage positions - ACTIVE MANAGEMENT                            |
//+------------------------------------------------------------------+
void ManagePositions()
{
   int totalPositions = PositionsTotal();
   if (totalPositions == 0)
      return;

   int closedCount = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol)
      {
         double profit = PositionGetDouble(POSITION_PROFIT);
         long openTime = PositionGetInteger(POSITION_TIME);
         long currentTime = TimeCurrent();
         double duration = (double)(currentTime - openTime); // seconds

         string positionType = PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY ? "BUY" : "SELL";

         // ULTRA-HFT Position Management Rules:

         // Rule 1: Take quick profit (very small)
         if (profit >= MinProfit)
         {
            Print("PROFIT TAKE: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }
         }

         // Rule 2: Cut losses very quickly
         if (profit <= MaxLoss)
         {
            Print("LOSS CUT: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }
         }

         // Rule 3: Close if held too long (very short time)
         if (duration > MaxHoldTime)
         {
            Print("TIME EXIT: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }
         }

         // Rule 4: Close if breakeven or small profit after short time
         if (duration > (MaxHoldTime / 3) && profit >= 0)
         {
            Print("QUICK EXIT: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close all positions                                              |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
   int count = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol)
      {
         if (trade.PositionClose(ticket))
         {
            count++;
         }
      }
   }
   if (count > 0)
   {
      // Print("Closed ", count, " existing positions");
   }
}

//+------------------------------------------------------------------+
//| Get number of open positions                                     |
//+------------------------------------------------------------------+
int GetOpenPositions()
{
   int count = 0;
   for (int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionGetString(POSITION_SYMBOL) == _Symbol)
      {
         count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Check if trading is allowed                                      |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   lastRejectReason = "";

   if (dailyLossLimitReached)
   {
      lastRejectReason = "Daily loss limit reached";
      return false;
   }

   // Check if trading is allowed by the server
   if (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
   {
      lastRejectReason = "Trading not allowed in terminal settings";
      return false;
   }

   if (!MQLInfoInteger(MQL_TRADE_ALLOWED))
   {
      lastRejectReason = "Trading not allowed in program properties";
      return false;
   }

   // Check if symbol is selected and visible
   if (!SymbolInfoInteger(_Symbol, SYMBOL_SELECT))
   {
      lastRejectReason = "Symbol not selected";
      return false;
   }

   // Spread check
   double spread = (SymbolInfoDouble(_Symbol, SYMBOL_ASK) -
                    SymbolInfoDouble(_Symbol, SYMBOL_BID)) /
                   _Point;
   if (spread > MaxSpread)
   {
      lastRejectReason = "Spread too high: " + DoubleToString(spread, 1) + " points";
      return false;
   }

   // Check if market is open
   long tradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if (tradeMode != SYMBOL_TRADE_MODE_FULL)
   {
      lastRejectReason = "Trading not allowed for symbol. Mode: " + IntegerToString(tradeMode);
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Manage risk and check limits                                     |
//+------------------------------------------------------------------+
void ManageRisk()
{
   // Calculate daily P&L based on DAILY BALANCE (not initial equity)
   double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   double dailyPL = (currentEquity - dailyBalance) / dailyBalance * 100;

   // Check daily loss limit
   if (dailyPL <= -MaxDailyLoss)
   {
      // Print("DAILY LOSS LIMIT REACHED: ", dailyPL, "% | Closing all positions");
      dailyLossLimitReached = true;
      CloseAllPositions();
      return;
   }

   // Check order rate limiting
   ulong currentTime = GetTickCount();
   if (currentTime - lastTradeTime < (1000 / MaxOrdersPerSecond))
   {
      return;
   }
}

//+------------------------------------------------------------------+
//| Calculate tick volume for a given bar (default: current bar)     |
//+------------------------------------------------------------------+
long GetTickVolume(int barIndex = 0)
{
   return (long)iVolume(_Symbol, PERIOD_CURRENT, barIndex);
}
//+------------------------------------------------------------------+