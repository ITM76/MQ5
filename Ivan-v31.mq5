//+------------------------------------------------------------------+
//|                      MA Crossover Strategy with Hedge Management |
//|                                     Copyright 2023, ForexAlpha Ltd |
//|                                          https://www.forexalpha.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, ForexAlpha Ltd"
#property link      "https://www.forexalpha.com"
#property version   "1.00"

//+------------------------------------------------------------------+
//| Input parameters                                                 |
//+------------------------------------------------------------------+
input int      FastMAPeriod = 9;        // Fast MA period
input int      SlowMAPeriod = 50;       // Slow MA period
input double   LotSize = 1.0;           // Fixed lot size (1.0)
input int      MagicNumber = 987654;    // EA magic number
input int      Slippage = 3;            // Maximum slippage in points
input double   ProfitThreshold = 20.0;  // USD profit threshold
input double   LossThreshold = -20.0;   // USD loss threshold for hedging
input ENUM_ORDER_TYPE_FILLING FillingType = ORDER_FILLING_FOK; // Order filling mode

//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
int fastMAHandle, slowMAHandle;
double fastMA[], slowMA[];
ulong mainPositionTicket = 0;
ulong hedgePositionTicket = 0;
double maxProfitReached = 0.0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Create MA indicators
   fastMAHandle = iMA(_Symbol, _Period, FastMAPeriod, 0, MODE_SMA, PRICE_CLOSE);
   slowMAHandle = iMA(_Symbol, _Period, SlowMAPeriod, 0, MODE_SMA, PRICE_CLOSE);
   
   if(fastMAHandle == INVALID_HANDLE || slowMAHandle == INVALID_HANDLE)
   {
      Print("Error creating MA indicators");
      return(INIT_FAILED);
   }
   
   // Set as series
   ArraySetAsSeries(fastMA, true);
   ArraySetAsSeries(slowMA, true);
   
   // Check filling mode
   long filling_mode;
   if(!SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE, filling_mode))
   {
      Print("Error getting filling mode");
      return(INIT_FAILED);
   }
   
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Release indicator handles
   if(fastMAHandle != INVALID_HANDLE) IndicatorRelease(fastMAHandle);
   if(slowMAHandle != INVALID_HANDLE) IndicatorRelease(slowMAHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Get current MA values
   if(CopyBuffer(fastMAHandle, 0, 0, 3, fastMA) < 3 || CopyBuffer(slowMAHandle, 0, 0, 3, slowMA) < 3)
   {
      Print("Error copying MA buffers");
      return;
   }
   
   // Check for crossover signals
   bool buySignal = false;
   bool sellSignal = false;
   
   // Check for bullish crossover (fast MA crosses above slow MA)
   if(fastMA[1] <= slowMA[1] && fastMA[0] > slowMA[0])
   {
      buySignal = true;
   }
   
   // Check for bearish crossover (fast MA crosses below slow MA)
   if(fastMA[1] >= slowMA[1] && fastMA[0] < slowMA[0])
   {
      sellSignal = true;
   }
   
   // Check existing positions
   CheckExistingPositions();
   
   // Manage main position
   if(mainPositionTicket != 0)
   {
      ManageMainPosition();
   }
   
   // Manage hedge position
   if(hedgePositionTicket != 0)
   {
      ManageHedgePosition();
   }
   
   // Execute new trades only if no main position exists
   if(mainPositionTicket == 0)
   {
      if(buySignal)
      {
         mainPositionTicket = OpenTrade(ORDER_TYPE_BUY);
         maxProfitReached = 0.0;
      }
      else if(sellSignal)
      {
         mainPositionTicket = OpenTrade(ORDER_TYPE_SELL);
         maxProfitReached = 0.0;
      }
   }
}

//+------------------------------------------------------------------+
//| Check existing positions                                         |
//+------------------------------------------------------------------+
void CheckExistingPositions()
{
   mainPositionTicket = 0;
   hedgePositionTicket = 0;
   
   for(int i = PositionsTotal()-1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if(PositionSelectByTicket(ticket))
      {
         if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == MagicNumber)
         {
            if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
            {
               if(mainPositionTicket == 0 && hedgePositionTicket == 0)
               {
                  mainPositionTicket = ticket;
               }
               else if(hedgePositionTicket == 0)
               {
                  hedgePositionTicket = ticket;
               }
            }
            else if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL)
            {
               if(mainPositionTicket == 0 && hedgePositionTicket == 0)
               {
                  mainPositionTicket = ticket;
               }
               else if(hedgePositionTicket == 0)
               {
                  hedgePositionTicket = ticket;
               }
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Manage main position                                             |
//+------------------------------------------------------------------+
void ManageMainPosition()
{
   if(!PositionSelectByTicket(mainPositionTicket)) return;
   
   double currentProfit = PositionGetDouble(POSITION_PROFIT);
   
   // Update max profit reached
   if(currentProfit > maxProfitReached)
   {
      maxProfitReached = currentProfit;
   }
   
   // Check if profit has fallen by $20 from peak but still positive
   if(maxProfitReached >= ProfitThreshold && 
      (currentProfit <= (maxProfitReached - 20.0)) && 
      currentProfit >= ProfitThreshold)
   {
      ClosePosition(mainPositionTicket);
      mainPositionTicket = 0;
      maxProfitReached = 0.0;
      return;
   }
   
   // Check if loss exceeds threshold and no hedge exists
   if(currentProfit <= LossThreshold && hedgePositionTicket == 0)
   {
      // Open hedge position in opposite direction
      if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
      {
         hedgePositionTicket = OpenTrade(ORDER_TYPE_SELL);
      }
      else
      {
         hedgePositionTicket = OpenTrade(ORDER_TYPE_BUY);
      }
   }
}

//+------------------------------------------------------------------+
//| Manage hedge position                                            |
//+------------------------------------------------------------------+
void ManageHedgePosition()
{
   if(!PositionSelectByTicket(hedgePositionTicket)) return;
   
   // Get current MA values again for confirmation
   if(CopyBuffer(fastMAHandle, 0, 0, 3, fastMA) < 3 || CopyBuffer(slowMAHandle, 0, 0, 3, slowMA) < 3)
   {
      return;
   }
   
   // Check if we have clear direction confirmation
   bool closeHedge = false;
   
   if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY && fastMA[0] > slowMA[0])
   {
      closeHedge = true; // Confirmed uptrend, close sell hedge
   }
   else if(PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_SELL && fastMA[0] < slowMA[0])
   {
      closeHedge = true; // Confirmed downtrend, close buy hedge
   }
   
   if(closeHedge)
   {
      ClosePosition(hedgePositionTicket);
      hedgePositionTicket = 0;
      
      // Also close the original position if it's still open
      if(PositionSelectByTicket(mainPositionTicket))
      {
         ClosePosition(mainPositionTicket);
         mainPositionTicket = 0;
      }
   }
}

//+------------------------------------------------------------------+
//| Function to open a trade                                         |
//+------------------------------------------------------------------+
ulong OpenTrade(ENUM_ORDER_TYPE orderType)
{
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);
   
   double price = (orderType == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = LotSize;
   request.type = orderType;
   request.price = price;
   request.deviation = Slippage;
   request.magic = MagicNumber;
   request.type_filling = FillingType;
   
   // Try different filling modes if default fails
   if(!OrderSend(request, result))
   {
      Print("OrderSend failed: ", GetLastError(), " Trying alternative filling mode");
      
      // Try alternative filling mode
      request.type_filling = ORDER_FILLING_IOC;
      if(!OrderSend(request, result))
      {
         Print("OrderSend failed again: ", GetLastError());
         return 0;
      }
   }
   
   Print("Trade executed: ", result.comment, " Ticket: ", result.order);
   return result.order;
}

//+------------------------------------------------------------------+
//| Function to close a position                                     |
//+------------------------------------------------------------------+
void ClosePosition(ulong ticket)
{
   if(!PositionSelectByTicket(ticket)) return;
   
   MqlTradeRequest request;
   MqlTradeResult result;
   ZeroMemory(request);
   ZeroMemory(result);
   
   ENUM_ORDER_TYPE type = (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY) ? ORDER_TYPE_SELL : ORDER_TYPE_BUY;
   double price = (type == ORDER_TYPE_BUY) ? SymbolInfoDouble(_Symbol, SYMBOL_ASK) : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   
   request.action = TRADE_ACTION_DEAL;
   request.position = ticket;
   request.symbol = _Symbol;
   request.volume = PositionGetDouble(POSITION_VOLUME);
   request.type = type;
   request.price = price;
   request.deviation = Slippage;
   request.magic = MagicNumber;
   request.type_filling = FillingType;
   
   if(!OrderSend(request, result))
   {
      Print("Failed to close position: ", GetLastError(), " Trying alternative filling mode");
      
      // Try alternative filling mode
      request.type_filling = ORDER_FILLING_IOC;
      if(!OrderSend(request, result))
      {
         Print("Failed to close position again: ", GetLastError());
      }
      else
      {
         Print("Position closed: ", result.comment, " Profit: ", PositionGetDouble(POSITION_PROFIT));
      }
   }
   else
   {
      Print("Position closed: ", result.comment, " Profit: ", PositionGetDouble(POSITION_PROFIT));
   }
}
//+------------------------------------------------------------------+