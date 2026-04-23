//+------------------------------------------------------------------+
//|                                                HFT_Expert_v2.mq5  |
//|                                Improved — cooldown, debouncing,   |
//|                                momentum filter, trend filter etc. |
//+------------------------------------------------------------------+
#property copyright "Improved by ChatGPT"
#property version "2.00"

#include <Arrays/ArrayDouble.mqh>
#include <Indicators/Indicators.mqh>
#include <Trade/Trade.mqh>

//--- Input parameters
input group "=== HFT Strategy Settings ===" input bool EnableMomentum = true; // Enable Momentum Strategy
input int MaxOrdersPerSecond = 10;                                            // Maximum orders per second (soft)
input double MaxSpread = 10.0;                                                // Maximum allowed spread (points)

input group "=== Risk Management ===" input double RiskPerTrade = 0.1; // Risk per trade (not used directly)
input double MaxDailyLoss = 10.0;                                      // Daily loss limit in percent
input double MaxPositionSize = 0.01;                                   // Max single position size
input int MaxConcurrentTrades = 3;                                     // Maximum concurrent trades total
input int MaxConcurrentPerDirection = 1;                               // Max concurrent trades per direction

input group "=== Momentum Parameters ===" input int MomentumPeriod = 2; // Momentum lookback (updates)
input double MomentumThreshold = 0.0005;                                // Stronger threshold (adjustable)
input double Mom_LotSize = 0.01;                                        // Default lot size
input int MaxHoldTime = 80;                                             // Max hold time in seconds
input double MinProfit = 0.2;                                           // Profit take in account currency
input double MaxLoss = -0.1;                                            // Loss cut in account currency

input group "=== Trend Filter ===" input bool UseTrendFilter = true; // Use 9/50 MA trend filter
input int FastMAPeriod = 9;
input int SlowMAPeriod = 50;

input group "=== Technical Settings ===" input int Slippage = 3; // Allowed slippage in points
input bool UseECNBroker = false;                                 // ECN broker

//--- Debounce / cooldown
input int TradeCooldownMs = 2000; // 2 seconds (chosen option 2)

//--- Global objects & variables
CTrade trade;
CArrayDouble priceHistory;
CArrayDouble volumeHistory;
ulong lastTradeTime = 0; // last time an order was sent or position closed
int orderCount = 0;
double initialEquity = 0;
double dailyBalance = 0;
datetime lastDayChecked = 0;
double lastPrice = 0;
long lastVolume = 0;
int tickCounter = 0;
string lastRejectReason = "";
bool dailyLossLimitReached = false;

//--- Signal edge detection
bool prevBuySignal = false;
bool prevSellSignal = false;

//+------------------------------------------------------------------+
//| Initialization                                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(12345);
   trade.SetDeviationInPoints(Slippage);

   if (UseECNBroker)
      trade.SetTypeFilling(ORDER_FILLING_FOK);
   else
      trade.SetTypeFilling(ORDER_FILLING_RETURN);

   priceHistory.Clear();
   volumeHistory.Clear();

   initialEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   dailyBalance = initialEquity;
   lastDayChecked = TimeCurrent();
   dailyLossLimitReached = false;

   // close existing symbol positions (optional)
   CloseAllPositions();

   // set a millisecond timer for non-blocking periodic tasks (be conservative)
   EventSetMillisecondTimer(100);

   Print("HFT_Expert_v2 initialized. Cooldown (ms): ", TradeCooldownMs);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Deinitialization                                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   EventKillTimer();
   Print("HFT_Expert_v2 deinitialized. Ticks: ", tickCounter, " Orders: ", orderCount,
         " Final Equity: ", AccountInfoDouble(ACCOUNT_EQUITY));
}

//+------------------------------------------------------------------+
//| Tick handler                                                     |
//+------------------------------------------------------------------+
void OnTick()
{
   tickCounter++;

   CheckDailyReset();

   if (dailyLossLimitReached)
   {
      if (tickCounter % 100 == 0)
         Print("DAILY LOSS LIMIT REACHED - Trading stopped for today");
      return;
   }

   if (!IsTradingAllowed())
      return;

   UpdateMarketData();

   // active position management first
   ManagePositions();

   // status logging
   if (tickCounter % 30 == 0)
   {
      double currentMomentum = CalculateMomentum();
      int openPositions = GetOpenPositions();
      double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
      double dailyPL = (dailyBalance != 0.0) ? (currentEquity - dailyBalance) / dailyBalance * 100.0 : 0.0;
      PrintFormat("Status | Momentum: %.9f | Positions: %d/%d | Daily P&L: %.3f%%", currentMomentum, openPositions, MaxConcurrentTrades, dailyPL);
   }

   // execute strategies
   if (EnableMomentum)
      ExecuteMomentumStrategy();

   // risk manager
   ManageRisk();
}

//+------------------------------------------------------------------+
//| Timer                                                          |
//+------------------------------------------------------------------+
void OnTimer()
{
   // reserved - could be used for periodic cleanups, but heavy logic stays in OnTick
}

//+------------------------------------------------------------------+
//| Update market arrays                                              |
//+------------------------------------------------------------------+
void UpdateMarketData()
{
   MqlTick last_tick;
   if (SymbolInfoTick(_Symbol, last_tick))
   {
      double currentPrice = (last_tick.ask + last_tick.bid) / 2.0;
      double currentVolume = (double)last_tick.volume;

      priceHistory.Add(currentPrice);
      volumeHistory.Add(currentVolume);

      lastPrice = currentPrice;
      lastVolume = last_tick.volume;

      if (priceHistory.Total() > 200)
      {
         priceHistory.Delete(0);
         volumeHistory.Delete(0);
      }
   }
}

//+------------------------------------------------------------------+
//| Momentum strategy with debouncing & trend filter                 |
//+------------------------------------------------------------------+
void ExecuteMomentumStrategy()
{
   int total = (int)priceHistory.Total();
   if (total < MomentumPeriod + 1)
      return;

   double momentum = CalculateMomentum();

   // apply momentum threshold
   bool rawBuy = (momentum > MomentumThreshold);
   bool rawSell = (momentum < -MomentumThreshold);

   // optional trend filter using MA
   if (UseTrendFilter && !IsTrendAllow(rawBuy, rawSell))
   {
      rawBuy = false;
      rawSell = false;
   }

   // edge detection: only trigger when signal flips from false->true
   bool buySignal = rawBuy && !prevBuySignal;
   bool sellSignal = rawSell && !prevSellSignal;

   prevBuySignal = rawBuy;
   prevSellSignal = rawSell;

   // Respect cooldown since last trade or close
   if (GetTickCount() - lastTradeTime < (ulong)TradeCooldownMs)
      return;

   // Rate limiting: small soft guard
   if (GetTickCount() - lastTradeTime < (ulong)(1000 / MathMax(1, MaxOrdersPerSecond)))
      return;

   // do not open if too many positions
   if (GetOpenPositions() >= MaxConcurrentTrades)
      return;

   // per-direction concurrency guards
   int buysOpen = GetOpenPositionsByType(POSITION_TYPE_BUY);
   int sellsOpen = GetOpenPositionsByType(POSITION_TYPE_SELL);

   if (buySignal && buysOpen < MaxConcurrentPerDirection)
   {
      if (EnterMarketOrder(ORDER_TYPE_BUY, Mom_LotSize))
      {
         PrintFormat("BUY executed | Momentum=%.9f", momentum);
         lastTradeTime = GetTickCount();
      }
   }

   if (sellSignal && sellsOpen < MaxConcurrentPerDirection)
   {
      if (EnterMarketOrder(ORDER_TYPE_SELL, Mom_LotSize))
      {
         PrintFormat("SELL executed | Momentum=%.9f", momentum);
         lastTradeTime = GetTickCount();
      }
   }
}

//+------------------------------------------------------------------+
//| Momentum calculation                                              |
//+------------------------------------------------------------------+
double CalculateMomentum()
{
   int total = (int)priceHistory.Total();
   if (total <= MomentumPeriod)
      return 0.0;

   double currentPrice = priceHistory.At(total - 1);
   double pastPrice = priceHistory.At(total - 1 - MomentumPeriod);

   if (pastPrice == 0.0)
      return 0.0;

   return (currentPrice - pastPrice) / pastPrice;
}

//+------------------------------------------------------------------+
//| Trend filter (moving averages)                                    |
//+------------------------------------------------------------------+
bool IsTrendAllow(bool rawBuy, bool rawSell)
{
   // compute simple moving averages on priceHistory if available
   int total = (int)priceHistory.Total();
   if (total < SlowMAPeriod)
      return true; // not enough data -> allow

   double fastMA = 0.0, slowMA = 0.0;
   for (int i = 0; i < FastMAPeriod; i++)
      fastMA += priceHistory.At(total - 1 - i);
   fastMA /= FastMAPeriod;

   for (int i = 0; i < SlowMAPeriod; i++)
      slowMA += priceHistory.At(total - 1 - i);
   slowMA /= SlowMAPeriod;

   // allow buy only when fastMA > slowMA, allow sell only when fastMA < slowMA
   if (rawBuy && fastMA <= slowMA)
      return false;
   if (rawSell && fastMA >= slowMA)
      return false;
   return true;
}

//+------------------------------------------------------------------+
//| Enter market order (uses CTrade)                                  |
//+------------------------------------------------------------------+
bool EnterMarketOrder(ENUM_ORDER_TYPE orderType, double lotSize)
{
   if (!IsTradingAllowed() || dailyLossLimitReached)
      return false;

   // Validate lot size
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   if (minLot <= 0.0 || lotStep <= 0.0)
   {
      Print("Invalid volume info for symbol");
      return false;
   }

   if (lotSize < minLot)
      lotSize = minLot;
   if (lotSize > maxLot)
      lotSize = maxLot;

   double steps = MathRound(lotSize / lotStep);
   lotSize = steps * lotStep;

   // set precision for volume normalization
   int volDecimals = 0;
   double tmp = lotStep;
   while (tmp < 1.0 && volDecimals < 8)
   {
      tmp *= 10.0;
      volDecimals++;
   }
   lotSize = NormalizeDouble(lotSize, volDecimals);

   bool res = false;
   if (orderType == ORDER_TYPE_BUY)
      res = trade.Buy(lotSize, _Symbol, 0.0, 0.0, 0.0, "HFT_v2_Buy");
   else if (orderType == ORDER_TYPE_SELL)
      res = trade.Sell(lotSize, _Symbol, 0.0, 0.0, 0.0, "HFT_v2_Sell");

   if (res)
   {
      orderCount++;
      lastTradeTime = GetTickCount();
      return true;
   }
   else
   {
      PrintFormat("Order failed: ret=%d comment=%s", trade.ResultRetcode(), trade.ResultComment());
      return false;
   }
}

//+------------------------------------------------------------------+
//| Manage positions — improved and safer                             |
//+------------------------------------------------------------------+
void ManagePositions()
{
   int total = PositionsTotal();
   if (total == 0)
      return;

   for (int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == INVALID_HANDLE)
         continue;
      if (!PositionSelectByTicket(ticket))
         continue;

      string posSymbol = PositionGetString(POSITION_SYMBOL);
      if (posSymbol != _Symbol)
         continue;

      double profit = PositionGetDouble(POSITION_PROFIT);
      ulong openTime = (ulong)PositionGetInteger(POSITION_TIME);
      double duration = (double)(TimeCurrent() - (datetime)openTime);
      ENUM_POSITION_TYPE ptype = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
      string positionType = (ptype == POSITION_TYPE_BUY) ? "BUY" : "SELL";

      // Take profit if exceeds MinProfit (account currency)
      if (profit >= MinProfit)
      {
         PrintFormat("Profit Take: %s | P: %.2f | T: %.1fs", positionType, profit, duration);
         if (trade.PositionClose(ticket))
         {
            lastTradeTime = GetTickCount();
            continue;
         }
      }

      // Cut losses quickly if below MaxLoss
      if (profit <= MaxLoss)
      {
         PrintFormat("Loss Cut: %s | P: %.2f | T: %.1fs", positionType, profit, duration);
         if (trade.PositionClose(ticket))
         {
            lastTradeTime = GetTickCount();
            continue;
         }
      }

      // Time exit guard
      if (duration > MaxHoldTime)
      {
         PrintFormat("Time Exit: %s | P: %.2f | T: %.1fs", positionType, profit, duration);
         if (trade.PositionClose(ticket))
         {
            lastTradeTime = GetTickCount();
            continue;
         }
      }

      // Quick exit: require small profit AND minimum hold to avoid immediate reopen
      double minHoldForQuick = MathMax(1.0, MaxHoldTime / 4.0);
      if (duration > minHoldForQuick && profit > 0.0 && profit < MinProfit)
      {
         PrintFormat("Quick Exit: %s | P: %.2f | T: %.1fs", positionType, profit, duration);
         if (trade.PositionClose(ticket))
         {
            lastTradeTime = GetTickCount();
            continue;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Close all positions for symbol                                    |
//+------------------------------------------------------------------+
void CloseAllPositions()
{
   int total = PositionsTotal();
   int closed = 0;
   for (int i = total - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == INVALID_HANDLE)
         continue;
      if (!PositionSelectByTicket(ticket))
         continue;
      string posSymbol = PositionGetString(POSITION_SYMBOL);
      if (posSymbol != _Symbol)
         continue;

      if (trade.PositionClose(ticket))
         closed++;
   }
   if (closed > 0)
      Print("Closed ", closed, " positions for symbol at init");
}

//+------------------------------------------------------------------+
//| Count open positions for current symbol                          |
//+------------------------------------------------------------------+
int GetOpenPositions()
{
   int cnt = 0;
   int total = PositionsTotal();
   for (int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == INVALID_HANDLE)
         continue;
      if (!PositionSelectByTicket(ticket))
         continue;
      if (PositionGetString(POSITION_SYMBOL) == _Symbol)
         cnt++;
   }
   return cnt;
}

//+------------------------------------------------------------------+
//| Count open positions by type                                      |
//+------------------------------------------------------------------+
int GetOpenPositionsByType(ENUM_POSITION_TYPE type)
{
   int cnt = 0;
   int total = PositionsTotal();
   for (int i = 0; i < total; i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket == INVALID_HANDLE)
         continue;
      if (!PositionSelectByTicket(ticket))
         continue;
      if (PositionGetString(POSITION_SYMBOL) != _Symbol)
         continue;
      if ((ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE) == type)
         cnt++;
   }
   return cnt;
}

//+------------------------------------------------------------------+
//| Trading allowed checks                                             |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   lastRejectReason = "";

   if (dailyLossLimitReached)
   {
      lastRejectReason = "Daily loss limit reached";
      return false;
   }

   if (!TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
   {
      lastRejectReason = "Trading not allowed in terminal";
      return false;
   }

   if (!MQLInfoInteger(MQL_TRADE_ALLOWED))
   {
      lastRejectReason = "Trading not allowed in program";
      return false;
   }

   if (!SymbolInfoInteger(_Symbol, SYMBOL_SELECT))
   {
      lastRejectReason = "Symbol not selected";
      return false;
   }

   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if (ask == 0.0 || bid == 0.0)
   {
      lastRejectReason = "Invalid price";
      return false;
   }

   double spreadPoints = (ask - bid) / _Point;
   if (spreadPoints > MaxSpread)
   {
      lastRejectReason = "Spread too high";
      return false;
   }

   long tradeMode = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_MODE);
   if (tradeMode != SYMBOL_TRADE_MODE_FULL)
   {
      lastRejectReason = "Trading not allowed for symbol. Mode: " + IntegerToString(tradeMode);
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Risk management                                                    |
//+------------------------------------------------------------------+
void ManageRisk()
{
   double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   double dailyPL = 0.0;
   if (dailyBalance != 0.0)
      dailyPL = (currentEquity - dailyBalance) / dailyBalance * 100.0;

   if (dailyPL <= -MaxDailyLoss)
   {
      PrintFormat("DAILY LOSS LIMIT REACHED: %.3f%% — Closing all positions", dailyPL);
      dailyLossLimitReached = true;
      CloseAllPositions();
   }
}

//+------------------------------------------------------------------+
//| Check daily reset                                                   |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
   datetime currentTime = TimeCurrent();
   MqlDateTime cd, ld;
   TimeToStruct(currentTime, cd);
   TimeToStruct(lastDayChecked, ld);

   if (cd.day != ld.day || cd.mon != ld.mon || cd.year != ld.year)
   {
      dailyBalance = AccountInfoDouble(ACCOUNT_EQUITY);
      dailyLossLimitReached = false;
      lastDayChecked = currentTime;
      Print("New day - daily balance reset to ", dailyBalance);
   }
}

//+------------------------------------------------------------------+
//| End of file                                                       |
//+------------------------------------------------------------------+
