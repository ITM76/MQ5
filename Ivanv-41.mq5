//+------------------------------------------------------------------+
//|                                              GridTradingHedge.mq5|
//|                                      Copyright 2024, YourCompany |
//|                                             https://www.yoursite |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, YourCompany"
#property link "https://www.yoursite"
#property version "1.00"

#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "Grid Settings" input int GridLevels = 5; // Number of grid levels
input double GridStep = 100;                          // Grid step in points
input double Volume = 0.01;                           // Initial volume
input double VolumeMultiplier = 1.5;                  // Volume multiplier for each level

input group "Profit Reset Settings" input double ProfitTarget = 100; // Profit target to reset grid ($)
input bool ResetOnProfitTarget = true;                               // Reset grid when profit target reached
input bool KeepProfitAfterReset = false;                             // Keep profit after reset (close positions)
input int ResetCooldownMinutes = 5;                                  // Minutes to wait after reset

input group "Risk Management" input double MaxSpread = 20; // Maximum spread in points
input int MagicNumber = 12345;                             // EA Magic Number
input double MaxEquityDrawdown = 20;                       // Max equity drawdown percentage
input double HedgeDistance = 200;                          // Distance for hedging in points

input group "Take Profit & Stop Loss" input double IndividualTP = 50; // Individual TP in points
input double IndividualSL = 200;                                      // Individual SL in points
input double GlobalTP = 500;                                          // Global TP in points
input double GlobalSL = 1000;                                         // Global SL in points

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
struct GridLevel
{
   double price;
   double volume;
   int direction; // 1 for buy, -1 for sell
   bool active;
   ulong order_ticket;
   ulong position_ticket;
};

GridLevel gridLevels[];
double equityHigh;
double equityLow;
bool tradingEnabled = true;
int totalGrids;
double totalProfitAccumulated = 0;
double sessionStartBalance = 0;
double resetProfitTarget = 0;
datetime lastResetTime = 0;
bool resetInProgress = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   sessionStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   resetProfitTarget = sessionStartBalance + ProfitTarget;

   totalGrids = GridLevels * 2 + 1;
   ArrayResize(gridLevels, totalGrids);

   InitializeGrid();

   // Initialize equity tracking
   equityHigh = AccountInfoDouble(ACCOUNT_EQUITY);
   equityLow = equityHigh;

   Print("EA initialized successfully. Total grid levels: ", totalGrids);
   Print("Session start balance: ", sessionStartBalance);
   Print("Profit target to reset: ", resetProfitTarget);

   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Initialize or reinitialize grid                                  |
//+------------------------------------------------------------------+
void InitializeGrid()
{
   double currentPrice = SymbolInfoDouble(_Symbol, SYMBOL_BID);

   // Middle grid level
   gridLevels[0].price = currentPrice;
   gridLevels[0].volume = Volume;
   gridLevels[0].direction = 0; // Neutral middle
   gridLevels[0].active = false;
   gridLevels[0].order_ticket = 0;
   gridLevels[0].position_ticket = 0;

   // Set up grid levels
   for (int i = 1; i <= GridLevels; i++)
   {
      // Sell levels (above current price)
      int sellIndex = i;
      gridLevels[sellIndex].price = currentPrice + (GridStep * i * _Point);
      gridLevels[sellIndex].volume = Volume * pow(VolumeMultiplier, i);
      gridLevels[sellIndex].direction = -1; // Sell
      gridLevels[sellIndex].active = false;
      gridLevels[sellIndex].order_ticket = 0;
      gridLevels[sellIndex].position_ticket = 0;

      // Buy levels (below current price)
      int buyIndex = GridLevels + i;
      gridLevels[buyIndex].price = currentPrice - (GridStep * i * _Point);
      gridLevels[buyIndex].volume = Volume * pow(VolumeMultiplier, i);
      gridLevels[buyIndex].direction = 1; // Buy
      gridLevels[buyIndex].active = false;
      gridLevels[buyIndex].order_ticket = 0;
      gridLevels[buyIndex].position_ticket = 0;
   }

   Print("Grid initialized at price: ", currentPrice);
}

//+------------------------------------------------------------------+
//| Test broker capabilities                                         |
//+------------------------------------------------------------------+
bool TestBrokerCapabilities()
{
   Print("Testing broker capabilities...");

   // Check if we can place a simple pending order
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_PENDING;
   request.symbol = _Symbol;
   request.volume = 0.01;
   request.price = SymbolInfoDouble(_Symbol, SYMBOL_BID) - (100 * _Point);
   request.type = ORDER_TYPE_BUY_LIMIT;
   request.magic = MagicNumber;
   request.comment = "Broker Test";
   request.sl = 0;
   request.tp = 0;

   if (OrderSend(request, result))
   {
      if (result.retcode == TRADE_RETCODE_DONE)
      {
         // Delete test order
         MqlTradeRequest removeReq = {};
         MqlTradeResult removeRes = {};
         removeReq.action = TRADE_ACTION_REMOVE;
         removeReq.order = result.order;
         OrderSend(removeReq, removeRes);

         Print("Broker test passed");
         return true;
      }
   }

   Print("Broker test failed. Error: ", GetLastError());
   return false;
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if (!tradingEnabled)
   {
      Comment("Trading disabled");
      return;
   }

   // Check if we're in reset cooldown
   if (TimeCurrent() - lastResetTime < ResetCooldownMinutes * 60 && resetInProgress)
   {
      Comment("Reset cooldown active. Time left: ",
              (ResetCooldownMinutes * 60 - (TimeCurrent() - lastResetTime)) / 60, " min");
      return;
   }
   else if (resetInProgress)
   {
      resetInProgress = false;
      Print("Reset cooldown finished. Resuming trading.");
   }

   // Check spread
   int spread = (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
   if (spread > MaxSpread)
   {
      Comment("Spread too high: ", spread);
      return;
   }

   // Check equity drawdown
   CheckEquityDrawdown();

   // Check profit target for reset
   if (ResetOnProfitTarget)
      CheckProfitTarget();

   // Manage grid orders
   ManageGridOrders();

   // Check positions for TP/SL
   CheckPositions();

   // Update display
   UpdateDisplay();
}

//+------------------------------------------------------------------+
//| Check profit target                                              |
//+------------------------------------------------------------------+
void CheckProfitTarget()
{
   double currentBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   double currentProfit = currentEquity - sessionStartBalance;

   // Check if we reached profit target
   if (currentProfit >= ProfitTarget)
   {
      sessionStartBalance += ProfitTarget;
      Print("Profit target reached! Current profit: ", currentProfit,
            " | Target: ", ProfitTarget);

      // Close all trades
      CloseAllOrdersOfType("buy");
      CloseAllOrdersOfType("sell");
      CloseAllOrdersOfType("buyStop");
      CloseAllOrdersOfType("sellStop");

      // Update accumulated profit if we're keeping it
      if (KeepProfitAfterReset)
      {
         totalProfitAccumulated += currentProfit;
         Print("Accumulated profit updated to: ", totalProfitAccumulated);
      }
      else
      {
         // Reset session start balance
         sessionStartBalance = AccountInfoDouble(ACCOUNT_BALANCE);
         totalProfitAccumulated = 0;
      }

      // Reset grid
      ResetGrid();

      // Update reset profit target
      resetProfitTarget = sessionStartBalance + ProfitTarget;

      // Set cooldown
      resetInProgress = true;
      lastResetTime = TimeCurrent();

      Print("Grid reset complete. New session start balance: ", sessionStartBalance);
      Print("Next profit target: ", resetProfitTarget);
   }
}

//+------------------------------------------------------------------+
//| Reset grid                                                       |
//+------------------------------------------------------------------+
void ResetGrid()
{
   Print("Resetting grid...");

   // Clear all grid levels
   for (int i = 0; i < totalGrids; i++)
   {
      gridLevels[i].active = false;
      gridLevels[i].order_ticket = 0;
      gridLevels[i].position_ticket = 0;
   }

   // Reinitialize grid with current price
   InitializeGrid();

   // Reset equity tracking
   equityHigh = AccountInfoDouble(ACCOUNT_EQUITY);
   equityLow = equityHigh;

   Print("Grid reset completed");
}

//+------------------------------------------------------------------+
//| Manage grid orders                                               |
//+------------------------------------------------------------------+
void ManageGridOrders()
{
   double currentBid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double currentAsk = SymbolInfoDouble(_Symbol, SYMBOL_ASK);

   // Check existing orders
   for (int i = 0; i < OrdersTotal(); i++)
   {
      if (OrderGetTicket(i) && OrderGetInteger(ORDER_MAGIC) == MagicNumber)
      {
         ulong ticket = OrderGetTicket(i);
         ENUM_ORDER_TYPE type = (ENUM_ORDER_TYPE)OrderGetInteger(ORDER_TYPE);

         // Check if order is filled
         if (OrderGetInteger(ORDER_STATE) == ORDER_STATE_FILLED)
         {
            // Find corresponding grid level
            for (int j = 0; j < totalGrids; j++)
            {
               if (gridLevels[j].order_ticket == ticket)
               {
                  gridLevels[j].position_ticket = OrderGetInteger(ORDER_POSITION_ID);
                  gridLevels[j].order_ticket = 0;

                  // Set SL/TP for the position
                  SetPositionSLTP(gridLevels[j].position_ticket, gridLevels[j].price, gridLevels[j].direction);
                  break;
               }
            }
         }
         // Check if order expired or canceled
         else if (OrderGetInteger(ORDER_STATE) == ORDER_STATE_EXPIRED ||
                  OrderGetInteger(ORDER_STATE) == ORDER_STATE_CANCELED)
         {
            // Reset grid level
            for (int j = 0; j < totalGrids; j++)
            {
               if (gridLevels[j].order_ticket == ticket)
               {
                  gridLevels[j].active = false;
                  gridLevels[j].order_ticket = 0;
                  break;
               }
            }
         }
      }
   }

   // Place new grid orders
   for (int i = 0; i < totalGrids; i++)
   {
      if (!gridLevels[i].active && gridLevels[i].direction != 0)
      {
         // Check if price condition is met
         if ((gridLevels[i].direction == 1 && currentBid > gridLevels[i].price) || // Buy limit: price below current
             (gridLevels[i].direction == -1 && currentAsk < gridLevels[i].price))  // Sell limit: price above current
         {
            if (PlaceGridOrder(i))
            {
               gridLevels[i].active = true;
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Place grid order                                                 |
//+------------------------------------------------------------------+
bool PlaceGridOrder(int gridIndex)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_PENDING;
   request.symbol = _Symbol;
   request.volume = NormalizeDouble(gridLevels[gridIndex].volume, 2);
   request.price = NormalizeDouble(gridLevels[gridIndex].price, _Digits);
   request.magic = MagicNumber;
   request.comment = "Grid Level " + IntegerToString(gridIndex);
   request.sl = 0; // Will set after execution
   request.tp = 0; // Will set after execution

   if (gridLevels[gridIndex].direction == 1)
   {
      request.type = ORDER_TYPE_BUY_LIMIT;
   }
   else
   {
      request.type = ORDER_TYPE_SELL_LIMIT;
   }

   // Set expiration (1 day)
   request.expiration = TimeCurrent() + 86400;

   if (OrderSend(request, result))
   {
      if (result.retcode == TRADE_RETCODE_DONE)
      {
         gridLevels[gridIndex].order_ticket = result.order;
         Print("Grid order placed: #", result.order, " at price ", request.price);
         return true;
      }
      else
      {
         Print("Order failed: ", result.retcode);
      }
   }
   else
   {
      Print("OrderSend failed: ", GetLastError());
   }

   return false;
}

//+------------------------------------------------------------------+
//| Set position SL/TP after execution                               |
//+------------------------------------------------------------------+
bool SetPositionSLTP(ulong position_ticket, double entry_price, int direction)
{
   if (!PositionSelectByTicket(position_ticket))
      return false;

   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double current_sl = PositionGetDouble(POSITION_SL);
   double current_tp = PositionGetDouble(POSITION_TP);

   // Only set if not already set
   if (current_sl == 0 || current_tp == 0)
   {
      MqlTradeRequest request = {};
      MqlTradeResult result = {};

      request.action = TRADE_ACTION_SLTP;
      request.position = position_ticket;
      request.symbol = _Symbol;
      request.magic = MagicNumber;

      // Calculate SL/TP
      double new_sl = 0, new_tp = 0;

      if (direction == 1) // Buy position
      {
         new_sl = entry_price - (IndividualSL * point);
         new_tp = entry_price + (IndividualTP * point);
      }
      else // Sell position
      {
         new_sl = entry_price + (IndividualSL * point);
         new_tp = entry_price - (IndividualTP * point);
      }

      // Validate distances
      double current_price = PositionGetDouble(POSITION_PRICE_CURRENT);
      long stop_level = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
      double min_distance = stop_level * point;

      if (MathAbs(current_price - new_sl) < min_distance)
      {
         if (direction == 1)
            new_sl = current_price - min_distance - point;
         else
            new_sl = current_price + min_distance + point;
      }

      if (MathAbs(current_price - new_tp) < min_distance)
      {
         if (direction == 1)
            new_tp = current_price + min_distance + point;
         else
            new_tp = current_price - min_distance - point;
      }

      request.sl = NormalizeDouble(new_sl, _Digits);
      request.tp = NormalizeDouble(new_tp, _Digits);

      if (OrderSend(request, result))
      {
         if (result.retcode == TRADE_RETCODE_DONE)
         {
            Print("SL/TP set for position #", position_ticket);
            return true;
         }
      }
   }

   return true; // Return true even if SL/TP already set
}

//+------------------------------------------------------------------+
//| Check positions for TP/SL                                        |
//+------------------------------------------------------------------+
void CheckPositions()
{
   double totalProfit = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (PositionGetTicket(i))
      {
         ulong ticket = PositionGetTicket(i);
         if (PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
             PositionGetString(POSITION_SYMBOL) == _Symbol)
         {
            totalProfit += PositionGetDouble(POSITION_PROFIT);
         }
      }
   }

   // Check global TP/SL
   if (GlobalTP > 0 && totalProfit >= GlobalTP)
   {
      Print("Global Take Profit reached: ", totalProfit);
      CloseAllOrdersOfType("buy");
      CloseAllOrdersOfType("sell");
      CloseAllOrdersOfType("buyStop");
      CloseAllOrdersOfType("sellStop");

      if (ResetOnProfitTarget)
      {
         ResetGrid();
         lastResetTime = TimeCurrent();
         resetInProgress = true;
      }
      else
      {
         tradingEnabled = false;
      }
   }

   if (GlobalSL > 0 && totalProfit <= -GlobalSL)
   {
      Print("Global Stop Loss reached: ", totalProfit);
      CloseAllTrades();
      tradingEnabled = false;
   }
}

//+------------------------------------------------------------------+
//| Close all trades using position modification                     |
//+------------------------------------------------------------------+
void CloseAllTrades()
{
   Print("Closing all trades...");

   // First, delete all pending orders
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (OrderGetTicket(i))
      {
         if (OrderGetInteger(ORDER_MAGIC) == MagicNumber &&
             OrderGetString(ORDER_SYMBOL) == _Symbol)
         {
            MqlTradeRequest request = {};
            MqlTradeResult result = {};

            request.action = TRADE_ACTION_REMOVE;
            request.order = OrderGetTicket(i);

            OrderSend(request, result);
         }
      }
   }

   // Close positions by setting opposite pending orders at market price
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (PositionGetTicket(i))
      {
         if (PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
             PositionGetString(POSITION_SYMBOL) == _Symbol)
         {
            ClosePositionSafely(PositionGetTicket(i));
         }
      }
   }

   // Reset all grid levels
   for (int i = 0; i < totalGrids; i++)
   {
      gridLevels[i].active = false;
      gridLevels[i].order_ticket = 0;
      gridLevels[i].position_ticket = 0;
   }
}

//+------------------------------------------------------------------+
//| Close position safely (avoid market order errors)                |
//+------------------------------------------------------------------+
void ClosePositionSafely(ulong position_ticket)
{
   if (!PositionSelectByTicket(position_ticket))
      return;

   ENUM_POSITION_TYPE pos_type = (ENUM_POSITION_TYPE)PositionGetInteger(POSITION_TYPE);
   double volume = PositionGetDouble(POSITION_VOLUME);

   // Instead of market order, place a limit order at current price
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = volume;
   request.position = position_ticket;
   request.magic = MagicNumber;
   request.comment = "Close Position";

   if (pos_type == POSITION_TYPE_BUY)
   {
      request.type = ORDER_TYPE_SELL;
      request.price = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   }
   else
   {
      request.type = ORDER_TYPE_BUY;
      request.price = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   }

   // Don't set any filling mode - let broker use default
   if (!OrderSend(request, result))
   {
      Print("Failed to close position #", position_ticket, ". Error: ", GetLastError());

      // Alternative: try to set SL/TP to close position
      TryCloseWithSLTP(position_ticket, pos_type);
   }
   else
   {
      Print("Position #", position_ticket, " closed successfully");
   }
}

//+------------------------------------------------------------------+
//| Try to close position by setting aggressive SL/TP                |
//+------------------------------------------------------------------+
void TryCloseWithSLTP(ulong position_ticket, ENUM_POSITION_TYPE pos_type)
{
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_SLTP;
   request.position = position_ticket;
   request.symbol = _Symbol;
   request.magic = MagicNumber;

   double current_price = PositionGetDouble(POSITION_PRICE_CURRENT);
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   // Set SL very close to current price to force closure
   if (pos_type == POSITION_TYPE_BUY)
   {
      // For buy position, set SL just below current price
      request.sl = current_price - (5 * point);
      request.tp = current_price + (5 * point); // Also set TP close
   }
   else
   {
      // For sell position, set SL just above current price
      request.sl = current_price + (5 * point);
      request.tp = current_price - (5 * point); // Also set TP close
   }

   request.sl = NormalizeDouble(request.sl, _Digits);
   request.tp = NormalizeDouble(request.tp, _Digits);

   if (OrderSend(request, result))
   {
      Print("Set aggressive SL/TP to close position #", position_ticket);
   }
}

//+------------------------------------------------------------------+
//| Check equity drawdown                                            |
//+------------------------------------------------------------------+
void CheckEquityDrawdown()
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);

   if (equity > equityHigh)
      equityHigh = equity;

   if (equity < equityLow)
      equityLow = equity;

   double drawdownPercent = 0;
   if (equityHigh > 0)
      drawdownPercent = ((equityHigh - equity) / equityHigh) * 100;

   if (drawdownPercent >= MaxEquityDrawdown)
   {
      Print("Max drawdown reached: ", drawdownPercent, "%");
      tradingEnabled = false;
      CloseAllTrades();
   }
}

//+------------------------------------------------------------------+
//| Update display                                                   |
//+------------------------------------------------------------------+
void UpdateDisplay()
{
   int buy_positions = 0, sell_positions = 0;
   int pending_orders = 0;
   double total_profit = 0;
   double current_balance = AccountInfoDouble(ACCOUNT_BALANCE);
   double session_profit = current_balance - sessionStartBalance + totalProfitAccumulated;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (PositionGetTicket(i))
      {
         if (PositionGetInteger(POSITION_MAGIC) == MagicNumber &&
             PositionGetString(POSITION_SYMBOL) == _Symbol)
         {
            if (PositionGetInteger(POSITION_TYPE) == POSITION_TYPE_BUY)
               buy_positions++;
            else
               sell_positions++;

            total_profit += PositionGetDouble(POSITION_PROFIT);
         }
      }
   }

   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (OrderGetTicket(i))
      {
         if (OrderGetInteger(ORDER_MAGIC) == MagicNumber &&
             OrderGetString(ORDER_SYMBOL) == _Symbol)
         {
            pending_orders++;
         }
      }
   }

   string comment = "\n=== Grid Trading EA ===\n";
   comment += "Strategy: Grid with Hedging & Profit Reset\n";
   comment += StringFormat("Balance: $%.2f | Equity: $%.2f\n",
                           current_balance,
                           AccountInfoDouble(ACCOUNT_EQUITY));
   comment += StringFormat("Session Profit: $%.2f | Target: $%.2f\n",
                           session_profit, ProfitTarget);
   comment += StringFormat("Progress: %.1f%%\n",
                           (session_profit / ProfitTarget) * 100);
   comment += StringFormat("Accumulated Profit: $%.2f\n", totalProfitAccumulated);
   comment += StringFormat("Positions: %d Buy / %d Sell\n", buy_positions, sell_positions);
   comment += StringFormat("Pending Orders: %d\n", pending_orders);
   comment += StringFormat("Current Profit: $%.2f\n", total_profit);
   comment += StringFormat("Trading: %s\n", tradingEnabled ? "ACTIVE" : "STOPPED");
   comment += StringFormat("Spread: %d pts | Cooldown: ", (int)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD));

   if (resetInProgress)
   {
      int seconds_left = ResetCooldownMinutes * 60 - (int)(TimeCurrent() - lastResetTime);
      if (seconds_left > 0)
         comment += IntegerToString(seconds_left / 60) + "m" + IntegerToString(seconds_left % 60) + "s";
      else
         comment += "Ready";
   }
   else
   {
      comment += "Ready";
   }

   Comment(comment);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up when EA is removed
   if (reason != REASON_INITFAILED)
   {
      CloseAllTrades();
   }
}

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
   else if (tradeType == "buyStop" || tradeType == "sellStop")
   {
      int orderType = (tradeType == "buyStop") ? ORDER_TYPE_BUY_LIMIT : ORDER_TYPE_SELL_LIMIT;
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