//+------------------------------------------------------------------+
//|                                          ResaltStrategy.mq5      |
//|                                    Generated from user request   |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Your Name"
#property link "https://www.example.com"
#property version "1.00"

// --- Input parameters ---------------------------------------------+
input double InpLotSize = 0.1;       // Fixed lot size
input int InpStopLoss = 200;         // Stop Loss (points)
input int InpTakeProfit = 400;       // Take Profit (points)
input int InpMagicNumber = 20250211; // EA unique ID
input bool InpUseTrailing = false;   // Use trailing stop?
input int InpTrailingStart = 150;    // Trailing start (points)
input int InpTrailingStop = 50;      // Trailing stop distance

// --- Global variables ---------------------------------------------+
int handle_ma_fast;          // handle for fast MA
int handle_ma_slow;          // handle for slow MA
double ma_fast[], ma_slow[]; // buffers for indicator values

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Set indicator buffers as series
   ArraySetAsSeries(ma_fast, true);
   ArraySetAsSeries(ma_slow, true);

   //--- Create handles for the example strategy (MA crossover)
   handle_ma_fast = iMA(_Symbol, _Period, 12, 0, MODE_EMA, PRICE_CLOSE);
   handle_ma_slow = iMA(_Symbol, _Period, 26, 0, MODE_EMA, PRICE_CLOSE);

   if (handle_ma_fast == INVALID_HANDLE || handle_ma_slow == INVALID_HANDLE)
   {
      Print("Error creating indicator handles");
      return INIT_FAILED;
   }

   //--- Initialization successful
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Release indicator handles
   if (handle_ma_fast != INVALID_HANDLE)
      IndicatorRelease(handle_ma_fast);
   if (handle_ma_slow != INVALID_HANDLE)
      IndicatorRelease(handle_ma_slow);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- Do not process in case of position open and Bars less than enough
   if (Bars(_Symbol, _Period) < 60)
      return;

   //--- Update indicator values
   if (CopyBuffer(handle_ma_fast, 0, 0, 3, ma_fast) < 3)
      return;
   if (CopyBuffer(handle_ma_slow, 0, 0, 3, ma_slow) < 3)
      return;

   //--- Check for open signal
   if (CountOpenPositions() == 0)
   {
      CheckForOpen();
   }
   else
   {
      CheckForClose();
      if (InpUseTrailing)
         TrailingStop();
   }
}

//+------------------------------------------------------------------+
//| Check for open position conditions                               |
//+------------------------------------------------------------------+
void CheckForOpen()
{
   // ----------------------------------------------------------------
   //   >>>>>>>   INSERT YOUR "RESALT" LOGIC HERE   <<<<<<<
   // ----------------------------------------------------------------
   // Example: Simple Moving Average crossover
   // Buy when fast MA crosses above slow MA (current > previous)
   // Sell when fast MA crosses below slow MA

   bool buySignal = (ma_fast[1] > ma_slow[1] && ma_fast[2] <= ma_slow[2]);
   bool sellSignal = (ma_fast[1] < ma_slow[1] && ma_fast[2] >= ma_slow[2]);

   if (buySignal)
   {
      OpenPosition(ORDER_TYPE_BUY);
   }
   else if (sellSignal)
   {
      OpenPosition(ORDER_TYPE_SELL);
   }
}

//+------------------------------------------------------------------+
//| Check for close position conditions                              |
//+------------------------------------------------------------------+
void CheckForClose()
{
   // ----------------------------------------------------------------
   //   >>>>>>>   INSERT YOUR "RESALT" EXIT LOGIC HERE   <<<<<<<
   // ----------------------------------------------------------------
   // Example: Close opposite signal appears
   // For a long position: close if fast MA crosses below slow MA
   // For a short position: close if fast MA crosses above slow MA

   bool closeLong = (ma_fast[1] < ma_slow[1] && ma_fast[2] >= ma_slow[2]);
   bool closeShort = (ma_fast[1] > ma_slow[1] && ma_fast[2] <= ma_slow[2]);

   if (PositionSelect(_Symbol))
   {
      ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);

      if (posType == POSITION_TYPE_BUY && closeLong)
         ClosePosition();
      else if (posType == POSITION_TYPE_SELL && closeShort)
         ClosePosition();
   }
}

//+------------------------------------------------------------------+
//| Open a market order (with filling mode)                         |
//+------------------------------------------------------------------+
void OpenPosition(ENUM_ORDER_TYPE command)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = InpLotSize;
   request.type = command;
   request.price = (command == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK)
                                               : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   request.deviation = 10;
   request.magic = InpMagicNumber;
   request.type_filling = GetFillingMode(); // <--- CRITICAL FIX

   // Stop Loss and Take Profit (unchanged)
   if (InpStopLoss > 0)
   {
      int slPoints = (command == ORDER_TYPE_BUY) ? -InpStopLoss : InpStopLoss;
      request.sl = NormalizeDouble(request.price + slPoints * _Point, _Digits);
   }
   if (InpTakeProfit > 0)
   {
      int tpPoints = (command == ORDER_TYPE_BUY) ? InpTakeProfit : -InpTakeProfit;
      request.tp = NormalizeDouble(request.price + tpPoints * _Point, _Digits);
   }

   if (!OrderSend(request, result))
      Print("OrderSend error: ", GetLastError(), " (filling mode: ", EnumToString(request.type_filling), ")");
   else
      Print("Order placed: ", result.order);
}

//+------------------------------------------------------------------+
//| Close the current position                                       |
//+------------------------------------------------------------------+
void ClosePosition()
{
   if (!PositionSelect(_Symbol))
      return;

   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.deviation = 10;
   request.magic = InpMagicNumber;
   request.type_filling = GetFillingMode(); // <--- CRITICAL FIX

   ENUM_POSITION_TYPE posType = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   if (posType == POSITION_TYPE_BUY)
   {
      request.type = ORDER_TYPE_SELL;
      request.price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   }
   else
   {
      request.type = ORDER_TYPE_BUY;
      request.price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   }

   if (!OrderSend(request, result))
      Print("Close error: ", GetLastError());
}

//+------------------------------------------------------------------+
//| Returns a supported order filling mode                          |
//| Compatible with all MQL5 versions and broker terminals          |
//+------------------------------------------------------------------+
ENUM_ORDER_TYPE_FILLING GetFillingMode()
{
   int filling = (int)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);

   // FOK (value 1) – highest priority
   if ((filling & SYMBOL_FILLING_FOK) == SYMBOL_FILLING_FOK)
      return ORDER_FILLING_FOK;

   // IOC (value 2) – second priority
   if ((filling & SYMBOL_FILLING_IOC) == SYMBOL_FILLING_IOC)
      return ORDER_FILLING_IOC;

   // If neither FOK nor IOC are supported, fallback to IOC.
   // (IOC is almost universally available.)
   return ORDER_FILLING_IOC;
}

//+------------------------------------------------------------------+
//| Count open positions (only for current symbol & magic)          |
//+------------------------------------------------------------------+
int CountOpenPositions()
{
   int count = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (PositionSelectByTicket(PositionGetTicket(i)))
      {
         if (PositionGetString(POSITION_SYMBOL) == _Symbol &&
             PositionGetInteger(POSITION_MAGIC) == InpMagicNumber)
            count++;
      }
   }
   return count;
}

//+------------------------------------------------------------------+
//| Simple trailing stop (break‑even)                                |
//+------------------------------------------------------------------+
void TrailingStop()
{
   if (!PositionSelect(_Symbol))
      return;

   double stopLoss = PositionGetDouble(POSITION_SL);
   double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
   double currentPrice = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
                             ? SymbolInfoDouble(_Symbol, SYMBOL_BID)
                             : SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   int points = (int)MathRound((currentPrice - openPrice) / _Point);

   //--- Activate trailing only after profit >= InpTrailingStart
   if (points < InpTrailingStart)
      return;

   double newSL;
   if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
   {
      newSL = currentPrice - InpTrailingStop * _Point;
      if (newSL > stopLoss)
         ModifyStopLoss(newSL);
   }
   else
   {
      newSL = currentPrice + InpTrailingStop * _Point;
      if (newSL < stopLoss || stopLoss == 0)
         ModifyStopLoss(newSL);
   }
}

//+------------------------------------------------------------------+
//| Modify position's stop loss                                      |
//+------------------------------------------------------------------+
void ModifyStopLoss(double newSL)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_SLTP;
   request.symbol = _Symbol;
   request.sl = newSL;
   request.tp = PositionGetDouble(POSITION_TP);
   request.magic = InpMagicNumber;

   if (!OrderSend(request, result))
      Print("Modify error: ", GetLastError());
}

//+------------------------------------------------------------------+