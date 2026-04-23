//+------------------------------------------------------------------+
//|                                           GoldScalpingEA.mq5     |
//|                        Based on concepts from article analysis   |
//|                                              For educational use |
//+------------------------------------------------------------------+
#property copyright "Educational Example Only"
#property link ""
#property version "1.00"
#property strict

//--- Input parameters for risk management
input double RiskPercentage = 1.0;  // Risk % per trade
input double FixedLotSize = 0.01;   // Fixed lot size (if not using risk%)
input int StopLossPips = 150;       // Stop Loss in points (Gold: 1 pip = 10 points)
input double RiskRewardRatio = 2.0; // Risk:Reward Ratio
input int MaxDailyTrades = 10;      // Maximum trades per day
input bool UseTrailingStop = true;  // Enable trailing stop
input int TrailingStart = 100;      // Points profit to activate trailing
input int TrailingStep = 50;        // Trailing step in points

//--- Input parameters for indicators
input int RSIPeriod = 14;        // RSI Period
input double RSIOverbought = 70; // RSI Overbought level
input double RSIOversold = 30;   // RSI Oversold level
input int BollingerPeriod = 20;  // Bollinger Bands Period
input double BollingerDev = 2.0; // Bollinger Bands Deviation
input int MAFastPeriod = 9;      // Fast MA Period
input int MASlowPeriod = 21;     // Slow MA Period

//--- Global variables
double takeProfitLevel;
double stopLossLevel;
int tradesToday = 0;
datetime lastTradeTime = 0;
datetime lastDailyReset = 0;

//--- Indicator handles
int rsiHandle;
int fastMAHandle;
int slowMAHandle;
int bbHandle;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   

   // Create indicator handles
   rsiHandle = iRSI(Symbol(), PERIOD_CURRENT, RSIPeriod, PRICE_CLOSE);
   if (rsiHandle == INVALID_HANDLE)
   {
      Print("Failed to create RSI indicator");
      return (INIT_FAILED);
   }

   fastMAHandle = iMA(Symbol(), PERIOD_CURRENT, MAFastPeriod, 0, MODE_SMA, PRICE_CLOSE);
   if (fastMAHandle == INVALID_HANDLE)
   {
      Print("Failed to create Fast MA indicator");
      return (INIT_FAILED);
   }

   slowMAHandle = iMA(Symbol(), PERIOD_CURRENT, MASlowPeriod, 0, MODE_SMA, PRICE_CLOSE);
   if (slowMAHandle == INVALID_HANDLE)
   {
      Print("Failed to create Slow MA indicator");
      return (INIT_FAILED);
   }

   bbHandle = iBands(Symbol(), PERIOD_CURRENT, BollingerPeriod, 0, BollingerDev, PRICE_CLOSE);
   if (bbHandle == INVALID_HANDLE)
   {
      Print("Failed to create Bollinger Bands indicator");
      return (INIT_FAILED);
   }

   // Reset daily trade counter
   ResetDailyCounter();

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Release indicator handles
   if (rsiHandle != INVALID_HANDLE)
      IndicatorRelease(rsiHandle);
   if (fastMAHandle != INVALID_HANDLE)
      IndicatorRelease(fastMAHandle);
   if (slowMAHandle != INVALID_HANDLE)
      IndicatorRelease(slowMAHandle);
   if (bbHandle != INVALID_HANDLE)
      IndicatorRelease(bbHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Reset daily counter at midnight
   if (TimeCurrent() >= lastDailyReset + 86400)
   {
      ResetDailyCounter();
   }

   // Check if we can open new trades
   if (!IsNewTradeAllowed())
      return;

   // Get current prices
   double ask = SymbolInfoDouble(Symbol(), SYMBOL_ASK);
   double bid = SymbolInfoDouble(Symbol(), SYMBOL_BID);
   double closeArray[1];

   // Get current close price
   if (CopyClose(Symbol(), PERIOD_CURRENT, 0, 1, closeArray) != 1)
   {
      Print("Failed to get current close price");
      return;
   }
   double currentClose = closeArray[0];

   // Get indicator values using CopyBuffer
   double rsiValue[1];
   double fastMAValue[1];
   double slowMAValue[1];
   double bbUpperValue[1];
   double bbLowerValue[1];

   // Get RSI value
   if (CopyBuffer(rsiHandle, 0, 0, 1, rsiValue) != 1)
   {
      Print("Failed to get RSI value");
      return;
   }

   // Get Fast MA value
   if (CopyBuffer(fastMAHandle, 0, 0, 1, fastMAValue) != 1)
   {
      Print("Failed to get Fast MA value");
      return;
   }

   // Get Slow MA value
   if (CopyBuffer(slowMAHandle, 0, 0, 1, slowMAValue) != 1)
   {
      Print("Failed to get Slow MA value");
      return;
   }

   // Get Bollinger Bands values
   // Buffer 0: Main line (middle band)
   // Buffer 1: Upper band
   // Buffer 2: Lower band
   if (CopyBuffer(bbHandle, 1, 0, 1, bbUpperValue) != 1)
   {
      Print("Failed to get BB Upper value");
      return;
   }

   if (CopyBuffer(bbHandle, 2, 0, 1, bbLowerValue) != 1)
   {
      Print("Failed to get BB Lower value");
      return;
   }

   // Check for buy signal
   if (CheckBuySignal(currentClose, rsiValue[0], fastMAValue[0], slowMAValue[0], bbUpperValue[0], bbLowerValue[0]))
   {
      OpenBuyOrder(ask, bid);
   }

   // Check for sell signal
   if (CheckSellSignal(currentClose, rsiValue[0], fastMAValue[0], slowMAValue[0], bbUpperValue[0], bbLowerValue[0]))
   {
      OpenSellOrder(ask, bid);
   }

   // Manage trailing stops for open positions
   if (UseTrailingStop)
   {
      ManageTrailingStops();
   }
}

//+------------------------------------------------------------------+
//| Check if new trade is allowed                                    |
//+------------------------------------------------------------------+
bool IsNewTradeAllowed()
{
   // Check if we already have an open position
   if (PositionsTotal() > 0)
      return false;

   // Check daily trade limit
   if (tradesToday >= MaxDailyTrades)
      return false;

   // Check minimum time between trades (e.g., 1 minute)
   if (TimeCurrent() - lastTradeTime < 60)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Example buy signal condition                                     |
//+------------------------------------------------------------------+
bool CheckBuySignal(double closePrice, double rsi, double fastMA, double slowMA, double bbUpper, double bbLower)
{
   // This is just an example - replace with actual strategy rules
   // Example: RSI oversold + price at lower Bollinger Band + fastMA > slowMA
   bool condition1 = (rsi < RSIOversold);
   bool condition2 = (closePrice <= bbLower);
   bool condition3 = (fastMA > slowMA); // Uptrend

   return (condition1 && condition2 && condition3);
}

//+------------------------------------------------------------------+
//| Example sell signal condition                                    |
//+------------------------------------------------------------------+
bool CheckSellSignal(double closePrice, double rsi, double fastMA, double slowMA, double bbUpper, double bbLower)
{
   // This is just an example - replace with actual strategy rules
   bool condition1 = (rsi > RSIOverbought);
   bool condition2 = (closePrice >= bbUpper);
   bool condition3 = (fastMA < slowMA); // Downtrend

   return (condition1 && condition2 && condition3);
}

//+------------------------------------------------------------------+
//| Open buy order                                                   |
//+------------------------------------------------------------------+
void OpenBuyOrder(double ask, double bid)
{
   double lotSize = CalculateLotSize();

   // Calculate stop loss and take profit
   // Gold: 1 pip = 10 points (0.01), so multiply by 10
   double pointValue = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
   double goldMultiplier = 1.0; // Adjust based on your broker

   // For most brokers, Gold (XAUUSD) has point = 0.001, pip = 0.01
   // So 1 pip = 10 points
   if (pointValue == 0.001)
      goldMultiplier = 10.0;

   stopLossLevel = ask - StopLossPips * pointValue * goldMultiplier;
   takeProfitLevel = ask + (StopLossPips * RiskRewardRatio) * pointValue * goldMultiplier;

   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = Symbol();
   request.volume = lotSize;
   request.type = ORDER_TYPE_BUY;
   request.price = ask;
   request.sl = stopLossLevel;
   request.tp = takeProfitLevel;
   request.deviation = 10;
   request.magic = 12345;
   request.comment = "Gold Scalping EA Buy";
   request.type_filling = ORDER_FILLING_FOK;
   request.type_time = ORDER_TIME_GTC;

   if (!OrderSend(request, result))
   {
      Print("Failed to open buy order. Error: ", GetLastError());
      return;
   }

   if (result.retcode == TRADE_RETCODE_DONE)
   {
      tradesToday++;
      lastTradeTime = TimeCurrent();
      Print("Buy order opened. Ticket: ", result.order,
            ", Price: ", result.price,
            ", SL: ", stopLossLevel,
            ", TP: ", takeProfitLevel);
   }
   else
   {
      Print("Order rejected. Retcode: ", result.retcode);
   }
}

//+------------------------------------------------------------------+
//| Open sell order                                                  |
//+------------------------------------------------------------------+
void OpenSellOrder(double ask, double bid)
{
   double lotSize = CalculateLotSize();

   // Calculate stop loss and take profit
   double pointValue = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
   double goldMultiplier = 1.0;

   if (pointValue == 0.001)
      goldMultiplier = 10.0;

   stopLossLevel = bid + StopLossPips * pointValue * goldMultiplier;
   takeProfitLevel = bid - (StopLossPips * RiskRewardRatio) * pointValue * goldMultiplier;

   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = Symbol();
   request.volume = lotSize;
   request.type = ORDER_TYPE_SELL;
   request.price = bid;
   request.sl = stopLossLevel;
   request.tp = takeProfitLevel;
   request.deviation = 10;
   request.magic = 12345;
   request.comment = "Gold Scalping EA Sell";
   request.type_filling = ORDER_FILLING_FOK;
   request.type_time = ORDER_TIME_GTC;

   if (!OrderSend(request, result))
   {
      Print("Failed to open sell order. Error: ", GetLastError());
      return;
   }

   if (result.retcode == TRADE_RETCODE_DONE)
   {
      tradesToday++;
      lastTradeTime = TimeCurrent();
      Print("Sell order opened. Ticket: ", result.order,
            ", Price: ", result.price,
            ", SL: ", stopLossLevel,
            ", TP: ", takeProfitLevel);
   }
   else
   {
      Print("Order rejected. Retcode: ", result.retcode);
   }
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk management                      |
//+------------------------------------------------------------------+
double CalculateLotSize()
{
   // For risk-based calculation:
   if (RiskPercentage > 0)
   {
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double riskAmount = accountBalance * RiskPercentage / 100.0;

      double pointValue = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
      double goldMultiplier = (pointValue == 0.001) ? 10.0 : 1.0;
      double stopLossPoints = StopLossPips * goldMultiplier;

      double tickSize = SymbolInfoDouble(Symbol(), SYMBOL_TRADE_TICK_SIZE);
      double tickValue = SymbolInfoDouble(Symbol(), SYMBOL_TRADE_TICK_VALUE);
      double lotStep = SymbolInfoDouble(Symbol(), SYMBOL_VOLUME_STEP);

      if (stopLossPoints > 0 && tickValue > 0)
      {
         double lotSize = riskAmount / (stopLossPoints * tickValue / tickSize);
         lotSize = MathFloor(lotSize / lotStep) * lotStep;
         lotSize = MathMax(lotSize, SymbolInfoDouble(Symbol(), SYMBOL_VOLUME_MIN));
         lotSize = MathMin(lotSize, SymbolInfoDouble(Symbol(), SYMBOL_VOLUME_MAX));

         return lotSize;
      }
   }

   // Fallback to fixed lot size
   return FixedLotSize;
}

//+------------------------------------------------------------------+
//| Manage trailing stops for open positions                         |
//+------------------------------------------------------------------+
void ManageTrailingStops()
{
   for (int i = 0; i < PositionsTotal(); i++)
   {
      ulong ticket = PositionGetTicket(i);
      if (ticket > 0 && PositionSelectByTicket(ticket))
      {
         if (PositionGetString(POSITION_SYMBOL) == Symbol())
         {
            double currentProfit = PositionGetDouble(POSITION_PROFIT);
            double currentPrice = PositionGetDouble(POSITION_PRICE_CURRENT);
            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);

            double pointValue = SymbolInfoDouble(Symbol(), SYMBOL_POINT);
            double goldMultiplier = (pointValue == 0.001) ? 10.0 : 1.0;

            // For long positions
            if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
               double profitInPoints = (currentPrice - openPrice) / pointValue;

               if (profitInPoints >= TrailingStart * goldMultiplier)
               {
                  double newStopLoss = currentPrice - TrailingStep * pointValue * goldMultiplier;
                  double currentStopLoss = PositionGetDouble(POSITION_SL);

                  if (newStopLoss > currentStopLoss)
                  {
                     MqlTradeRequest request = {};
                     MqlTradeResult result = {};

                     request.action = TRADE_ACTION_SLTP;
                     request.position = ticket;
                     request.symbol = Symbol();
                     request.sl = newStopLoss;
                     request.tp = PositionGetDouble(POSITION_TP);
                     request.magic = 12345;

                     if (OrderSend(request, result))
                     {
                        Print("Trailing stop updated for ticket ", ticket,
                              " from ", currentStopLoss, " to ", newStopLoss);
                     }
                  }
               }
            }
            // For short positions
            else if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
            {
               double profitInPoints = (openPrice - currentPrice) / pointValue;

               if (profitInPoints >= TrailingStart * goldMultiplier)
               {
                  double newStopLoss = currentPrice + TrailingStep * pointValue * goldMultiplier;
                  double currentStopLoss = PositionGetDouble(POSITION_SL);

                  if (newStopLoss < currentStopLoss || currentStopLoss == 0)
                  {
                     MqlTradeRequest request = {};
                     MqlTradeResult result = {};

                     request.action = TRADE_ACTION_SLTP;
                     request.position = ticket;
                     request.symbol = Symbol();
                     request.sl = newStopLoss;
                     request.tp = PositionGetDouble(POSITION_TP);
                     request.magic = 12345;

                     if (OrderSend(request, result))
                     {
                        Print("Trailing stop updated for ticket ", ticket,
                              " from ", currentStopLoss, " to ", newStopLoss);
                     }
                  }
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Reset daily trade counter                                        |
//+------------------------------------------------------------------+
void ResetDailyCounter()
{
   tradesToday = 0;
   MqlDateTime dt;
   TimeCurrent(dt);
   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;
   lastDailyReset = StructToTime(dt);
   Print("Daily trade counter reset at ", TimeToString(lastDailyReset));
}