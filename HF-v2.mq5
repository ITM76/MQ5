//+------------------------------------------------------------------+
//|                        HF-v2 Debug Version                       |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025"
#property version "1.02"

// Include trade classes
#include <Trade/OrderInfo.mqh>
#include <Trade/PositionInfo.mqh>
#include <Trade/Trade.mqh>

// Trade objects
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;

// Input parameters (same as original)
input group "Time Settings";
input int StartHour = 16; // Start hour for trading
input int EndHour = 22;   // End hour for trading

input group "Trade Settings";
input int MaxSpread = 5555; // Maximum spread limit in points

// Global variables
double CurrentSpread;
double MaxAllowedSpread;
double AdjustedOrderDistance;
double CalculatedStopLoss;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize trade object
   trade.SetExpertMagicNumber(123456);

   // Calculate maximum allowed spread in price terms
   MaxAllowedSpread = MaxSpread * _Point;

   // Initialize other required variables
   AdjustedOrderDistance = 50 * _Point; // Example value, adjust as needed
   CalculatedStopLoss = 100 * _Point;   // Example value, adjust as needed

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Debug header
   Print("\n======= New Tick =======",
         "\nTime: ", TimeCurrent(),
         "\nSymbol: ", _Symbol,
         "\nAsk: ", SymbolInfoDouble(_Symbol, SYMBOL_ASK),
         "\nBid: ", SymbolInfoDouble(_Symbol, SYMBOL_BID));

   // Get current time
   MqlDateTime BrokerTime;
   TimeCurrent(BrokerTime);
   Print("Broker Time: ", BrokerTime.hour, ":", BrokerTime.min);

   // Check trading hours
   bool timeOk = (BrokerTime.hour >= StartHour && BrokerTime.hour <= EndHour);
   Print("Time Filter - StartHour: ", StartHour, " EndHour: ", EndHour, " Allowed: ", timeOk);

   // Spread calculations
   double Ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double Bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   CurrentSpread = NormalizeDouble(Ask - Bid, _Digits);
   Print("Spread - Current: ", CurrentSpread,
         " Allowed Max: ", MaxAllowedSpread,
         " Acceptable: ", (CurrentSpread <= MaxAllowedSpread));

   // Position and order counts
   int totalPositions = PositionsTotal();
   int totalOrders = OrdersTotal();
   Print("Existing Positions: ", totalPositions, " Orders: ", totalOrders);

   // Count open positions and orders
   int buyPositions = 0, sellPositions = 0;
   int buyOrders = 0, sellOrders = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         if (posInfo.PositionType() == POSITION_TYPE_BUY)
            buyPositions++;
         else if (posInfo.PositionType() == POSITION_TYPE_SELL)
            sellPositions++;
      }
   }

   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.OrderType() == ORDER_TYPE_BUY_STOP)
            buyOrders++;
         if (ordInfo.OrderType() == ORDER_TYPE_SELL_STOP)
            sellOrders++;
      }
   }

   Print("Buy Positions: ", buyPositions, " Sell Positions: ", sellPositions,
         "\nBuy Orders: ", buyOrders, " Sell Orders: ", sellOrders);

   // Additional debug output
   Print("Tick processing complete");
   Print("=====================================");
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up if needed
}