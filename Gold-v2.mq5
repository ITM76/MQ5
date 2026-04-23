//+------------------------------------------------------------------+
//|                                                  HFT_Expert.mq5  |
//|                        Copyright 2023, MetaQuotes Software Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, MetaQuotes Software Corp."
#property link "https://www.mql5.com"
#property version "1.02" // Updated version for 8MA angle feature

//--- Includes
#include <Arrays/ArrayDouble.mqh>
#include <Math/Alglib/alglib.mqh> // For mathematical functions
#include <Trade/Trade.mqh>

CPositionInfo posInfo;

static input double InpCommission = 0.03; // Commission per lot
//--- Input parameters
input group "=== HFT Strategy Settings ===" input bool EnableMomentum = true; // Enable Momentum Strategy
input int MaxOrdersPerSecond = 20;                                            // Maximum orders per second
input double MaxSpread = 20.0;
input long InpMagicnumber = 123456; // Maximum allowed spread

input group "=== Risk Management ===" input double RiskPerTrade = 0.1; // Reduced risk per trade
input double MaxDailyLoss = 10.0;                                      // Increased daily loss limit
input double MaxPositionSize = 0.01;                                   // Reduced position size
input int MaxConcurrentTrades = 2;                                     // Reduced concurrent trades

input group "=== Momentum Parameters ===" input int MomentumPeriod = 2; // Ultra-fast signals
input double MomentumThreshold = 0.00002;                               // Very sensitive threshold
input double Mom_LotSize = 0.01;                                        // Small lot size
input int MaxHoldTime = 80;                                             // Reduced to 10 seconds
input double MinProfit = 0.6;                                           // Reduced profit target
input double MaxLoss = -0.3;                                            // Reduced loss limit

//--- NEW: 8MA Angle Parameters
input group "=== 8MA Angle Filter ===" input bool Enable8MAAngleFilter = true; // Enable 8MA angle filter
input int MA_Period = 8;                                                       // Moving Average period
input int AngleLookback = 3;                                                   // Bars to look back for angle calculation
input double AngleThreshold = 5.0;                                             // Minimum angle in degrees for entry
input ENUM_MA_METHOD MA_Method = MODE_SMA;                                     // MA calculation method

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

//--- NEW: 8MA variables
double ma8Buffer[];   // Buffer for 8MA values
double angleBuffer[]; // Buffer for angle values
int handleMA8;        // Handle for 8MA indicator
datetime dayStart;
double dayValue = 0.0;
double dayValuePrev = DBL_MIN;
double buyProfit = 0.0;
double sellProfit = 0.0;
int buyOrders = 0;
int sellOrders = 0;
string selectedOrderType = "";

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Initialize trade object
   trade.SetExpertMagicNumber(InpMagicnumber);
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

   //--- NEW: Initialize 8MA indicator
   handleMA8 = iMA(_Symbol, PERIOD_CURRENT, MA_Period, 0, MA_Method, PRICE_CLOSE);
   if (handleMA8 == INVALID_HANDLE)
   {
      Print("Failed to create MA indicator!");
      return INIT_FAILED;
   }

   //--- Set buffer sizes
   ArraySetAsSeries(ma8Buffer, true);
   ArraySetAsSeries(angleBuffer, true);

   //--- CRITICAL FIX: Reset equity tracking
   initialEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   dailyBalance = initialEquity; // Start fresh daily balance
   lastDayChecked = TimeCurrent();
   dailyLossLimitReached = false;

   dayStart = TimeCurrent();

   //--- Close all existing positions on start
   CloseAllPositions();

   //--- Set timer for high-frequency updates
   EventSetMillisecondTimer(50);

   Print("=== HFT EA INITIALIZATION ===");
   Print("Initial Equity: ", initialEquity);
   Print("Daily Balance: ", dailyBalance);
   Print("Momentum Threshold: ", MomentumThreshold, " | Period: ", MomentumPeriod);
   Print("8MA Angle Filter: ", (Enable8MAAngleFilter ? "ENABLED" : "DISABLED"));
   Print("MA Period: ", MA_Period, " | Angle Threshold: ", AngleThreshold, "°");
   Print("Max Daily Loss: ", MaxDailyLoss, "% | Max Positions: ", MaxConcurrentTrades);

   Print("HFT Expert Advisor initialized successfully");
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Release indicator handle
   if (handleMA8 != INVALID_HANDLE)
   {
      IndicatorRelease(handleMA8);
   }

   EventKillTimer();
   Print("=== HFT EA STATISTICS ===");
   Print("Total Ticks Processed: ", tickCounter);
   Print("Total Orders Placed: ", orderCount);
   Print("Final Equity: ", AccountInfoDouble(ACCOUNT_EQUITY));
   Print("HFT Expert Advisor deinitialized");
}

//+------------------------------------------------------------------+
//| Get today's closed trade profit for current symbol/magic         |
//+------------------------------------------------------------------+
double GetTodayProfit()
{
   double todayProfit = 0.0;
   // buyProfit = 0.0;
   // sellProfit = 0.0;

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
      /*if (positionType == "BUY")
      {
         buyProfit += profit;
      }
      else if (positionType == "SELL")
      {
         sellProfit += profit;
      }*/
      // Only count closed deals for this symbol, magic, and today
      if (symbol == _Symbol && magic == InpMagicnumber && closeTime >= dayStart && entryType == DEAL_ENTRY_OUT && (positionType == "BUY" || positionType == "SELL"))
         todayProfit += profit;
   }
   return todayProfit;
}

void UpdateDayValue()
{
   dayValue = GetTodayProfit();
   dayValue += (buyProfit + sellProfit) - (buyOrders + sellOrders) * InpCommission * Mom_LotSize;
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
         Print("DAILY LOSS LIMIT REACHED - Trading stopped for today");
      return;
   }

   //--- Check trading conditions
   if (!IsTradingAllowed())
   {
      return;
   }

   //--- Update price and volume history
   UpdateMarketData();

   //--- NEW: Update 8MA and calculate angle
   Update8MAAngle();

   UpdateDayValue();

   //--- Manage positions FIRST (close old ones before opening new)
   ManagePositions();

   //--- Log strategy conditions occasionally
   if (tickCounter % 30 == 0)
   {
      double currentMomentum = CalculateMomentum();
      int openPositions = GetOpenPositions();
      double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      double dailyPL = (currentEquity - dailyBalance) / dailyBalance * 100;
      double currentAngle = (ArraySize(angleBuffer) > 0) ? angleBuffer[0] : 0;

      Print("Status | Momentum: ", NormalizeDouble(currentMomentum, 6),
            " | 8MA Angle: ", NormalizeDouble(currentAngle, 2), "°",
            " | Positions: ", openPositions, "/", MaxConcurrentTrades,
            " | Daily P&L: ", NormalizeDouble(dailyPL, 2), "%");
   }

   string fullComment = "";
   fullComment += "==== PROFIT & RECOVERY ====\n";
   fullComment += "DayValue: " + DoubleToString(dayValue, 2) + "\n";
   fullComment += "Prev DayValue: " + DoubleToString(dayValuePrev == DBL_MIN ? 0 : dayValuePrev, 2) + "\n";
   fullComment += "Buy Profit: " + DoubleToString(buyProfit, 2) + "\n";
   fullComment += "Sell Profit: " + DoubleToString(sellProfit, 2) + "\n";
   fullComment += "==========================";
   Comment(fullComment);

   //--- Execute HFT strategies
   if (EnableMomentum)
      ExecuteMomentumStrategy();

   //--- Manage risk
   ManageRisk();
}

//+------------------------------------------------------------------+
//| Update 8MA and calculate angle                                   |
//+------------------------------------------------------------------+
void Update8MAAngle()
{
   if (handleMA8 == INVALID_HANDLE)
      return;

   //--- Copy MA values
   int copied = CopyBuffer(handleMA8, 0, 0, MA_Period + AngleLookback + 1, ma8Buffer);
   if (copied <= AngleLookback)
      return;

   //--- Calculate angle
   double currentMA = ma8Buffer[0];
   double pastMA = ma8Buffer[AngleLookback];

   // Avoid division by zero and invalid values
   if (pastMA == 0 || MathAbs(pastMA) < 0.000001)
   {
      angleBuffer[0] = 0;
      return;
   }

   // Calculate price change percentage over the lookback period
   double priceChangePercent = ((currentMA - pastMA) / pastMA) * 100;

   // Convert to angle (simplified calculation for HFT)
   // Using arctan to get angle in degrees: angle = arctan(priceChangePercent) * (180/π)
   double angleRad = MathArctan(priceChangePercent);
   double angleDeg = angleRad * (180.0 / M_PI);

   // Store in buffer
   if (ArraySize(angleBuffer) < 1)
   {
      ArrayResize(angleBuffer, 100);
      ArraySetAsSeries(angleBuffer, true);
   }

   angleBuffer[0] = angleDeg;

   // Shift previous values
   for (int i = ArraySize(angleBuffer) - 1; i > 0; i--)
   {
      angleBuffer[i] = angleBuffer[i - 1];
   }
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

      Print("=== NEW DAY STARTED ===");
      Print("New Daily Balance: ", dailyBalance);
      Print("Daily loss limit reset");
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
            if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
            {
               ulong ticket = posInfo.Ticket();
               double volume = posInfo.Volume();
               double posProfit = posInfo.Profit();
               double posDrawdown = AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE);
               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                  {
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  }
                  else
                     Print("Failed to close SELL position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Momentum Strategy with 8MA Angle Filter                          |
//+------------------------------------------------------------------+
void ExecuteMomentumStrategy()
{
   if (buyOrders == 0 && sellOrders == 0)
   {
      if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
      {
         sellOrders = 1;
      }
      if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
      {
         buyOrders = 1;
      }
   }
   if (priceHistory.Total() < MomentumPeriod)
   {
      return;
   }

   // Calculate momentum
   double momentum = CalculateMomentum();

   // Get current 8MA angle
   double currentAngle = 0;
   bool angleValid = false;
   if (Enable8MAAngleFilter)
   {
      currentAngle = (ArraySize(angleBuffer) > 0) ? angleBuffer[0] : 0;
      angleValid = (MathAbs(currentAngle) > 0.01); // Valid if non-zero
   }

   int openPositions = GetOpenPositions();

   // Check if we have room for new trades
   if (openPositions >= MaxConcurrentTrades + 1)
   {
      return;
   }

   // More sensitive momentum detection with angle filter
   if (MathAbs(momentum) > MomentumThreshold)
   {
      bool angleCondition = true;

      if (Enable8MAAngleFilter && angleValid)
      {
         // Angle filter logic:
         // For BUY: Positive momentum AND positive angle above threshold
         // For SELL: Negative momentum AND negative angle below threshold
         if (momentum > 0)
         {
            angleCondition = (currentAngle > AngleThreshold);
         }
         else if (momentum < 0)
         {
            angleCondition = (currentAngle < -AngleThreshold);
         }
      }

      if (angleCondition)
      {
         if (momentum > 0)
         {
            // Positive momentum - buy
            Print("MOMENTUM BUY: ", NormalizeDouble(momentum, 6),
                  " | 8MA Angle: ", NormalizeDouble(currentAngle, 2), "°");
            if (buyProfit > 0)
            {
               CloseAllOrdersOfType("sell");
               sellOrders = 0;
            }
            else
            {
               CloseAllOrdersOfType("buy");
               buyOrders = 0;
            }
            dayValuePrev = dayValue;
            /*if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
            {
               Print("BUY executed with positive angle");
            }*/
         }
         else if (momentum < 0)
         {
            // Negative momentum - sell
            Print("MOMENTUM SELL: ", NormalizeDouble(momentum, 6),
                  " | 8MA Angle: ", NormalizeDouble(currentAngle, 2), "°");
            if (sellProfit > 0)
            {
               CloseAllOrdersOfType("buy");
               buyOrders = 0;
            }
            else
            {
               CloseAllOrdersOfType("sell");
               sellOrders = 0;
            }
            dayValuePrev = dayValue;
            /*if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
            {
               Print("SELL executed with negative angle");
            }*/
         }
      }
      else if (Enable8MAAngleFilter)
      {
         // Angle condition not met
         if (tickCounter % 50 == 0)
         {
            Print("Momentum signal rejected - Angle condition not met: ",
                  NormalizeDouble(currentAngle, 2), "° (Threshold: ±", AngleThreshold, "°)");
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
      Print("Order failed: ", trade.ResultRetcodeDescription());
      return false;
   }
}

//+------------------------------------------------------------------+
//| Manage positions - ACTIVE MANAGEMENT                            |
//+------------------------------------------------------------------+
void ManagePositions()
{
   buyProfit = 0.0;
   sellProfit = 0.0;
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
         if (positionType == "BUY")
         {
            buyProfit += profit;
         }
         else
         {
            sellProfit += profit;
         }
         // Get current angle for exit decisions
         double currentAngle = (ArraySize(angleBuffer) > 0) ? angleBuffer[0] : 0;

         // ULTRA-HFT Position Management Rules:

         // Rule 1: Take quick profit (very small)
         if ((dayValue - dayValuePrev) >= MinProfit)
         {
            Print("Profit Take: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (buyOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
               {
                  buyOrders = 1;
               }
            }
            else if (sellOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
               {
                  sellOrders = 1;
               }
            }
            dayValuePrev = DBL_MIN;
            /*if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }*/
         }

         // Rule 2: Cut losses very quickly
         if ( (dayValue - dayValuePrev) <= MaxLoss)
         {
            Print("Loss Cut: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (buyOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
               {
                  buyOrders = 1;
               }
            }
            else if (sellOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
               {
                  sellOrders = 1;
               }
            }
            dayValuePrev = DBL_MIN;
            /*if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }*/
         }

         // Rule 3: Close if held too long (very short time)
         if (duration > MaxHoldTime && buyOrders + sellOrders == 1)
         {
            Print("Time Exit: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (buyOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
               {
                  buyOrders = 1;
               }
            }
            else if (sellOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
               {
                  sellOrders = 1;
               }
            }
            dayValuePrev = DBL_MIN;
            /*if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }*/
         }

         // Rule 4: Close if angle reverses
         if (Enable8MAAngleFilter && MathAbs(currentAngle) > 0.01)
         {
            // For long positions, close if angle turns negative
            if (sellOrders == 0 && currentAngle < -AngleThreshold / 2)
            {
               if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
               {
                  sellOrders = 1;
               }
               dayValuePrev = DBL_MIN;
               Print("Angle Reversal Exit BUY: ", positionType,
                     " | Angle: ", NormalizeDouble(currentAngle, 2), "°",
                     " | P: ", profit);

               /*if (trade.PositionClose(ticket))
               {
                  closedCount++;
                  continue;
               }*/
            }
            // For short positions, close if angle turns positive
            else if (buyOrders == 0 && currentAngle > AngleThreshold / 2)
            {
               if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
               {
                  buyOrders = 1;
               }
               dayValuePrev = DBL_MIN;
               Print("Angle Reversal Exit SELL: ", positionType,
                     " | Angle: ", NormalizeDouble(currentAngle, 2), "°",
                     " | P: ", profit);
               /*if (trade.PositionClose(ticket))
               {
                  closedCount++;
                  continue;
               }*/
            }
         }

         // Rule 5: Close if breakeven or small profit after short time
         if (duration > (MaxHoldTime / 3) && profit >= 0 && buyOrders + sellOrders == 1)
         {
            Print("Quick Exit: ", positionType, " | P: ", profit, " | T: ", duration, "s");
            if (buyOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
               {
                  buyOrders = 1;
               }
            }
            else if (sellOrders == 0)
            {
               if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
               {
                  sellOrders = 1;
               }
            }
            dayValuePrev = DBL_MIN;
            /*if (trade.PositionClose(ticket))
            {
               closedCount++;
               continue;
            }*/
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
      Print("Closed ", count, " existing positions");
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
      Print("DAILY LOSS LIMIT REACHED: ", dailyPL, "% | Closing all positions");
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