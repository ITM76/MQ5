//+------------------------------------------------------------------+
//|                                     TickSpeedDetector_MQL5.mq5  |
//|                      Copyright 2023, OpenAI & Your Name Here     |
//|                                                                  |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, OpenAI"
#property link "https://www.openai.com"
#property version "1.09" // Fixed "Unsupported filling mode" error

//--- Input Parameters for the User
input group "Detection Settings" input int DetectionPeriodSeconds = 5; // Time window in seconds to analyze for fast movement
input int MinPriceChangePoints = 10;                                   // Minimum price change in points to trigger a "Fast Move" alert

input group "Display & Alerts" input bool DisplayInfo = true; // Set to false to hide the on-chart comment
input bool AlertOnFastMove = true;                            // Enable pop-up and sound alerts on fast moves
input int AlertDisplayDurationSeconds = 30;                   // How long to show the alert message on the chart

input group "Trading Settings" input bool EnableTrading = false; // --- MASTER SWITCH FOR TRADING (DEFAULT IS FALSE FOR SAFETY) ---
input double LotSize = 0.01;                                     // Lot size for trades
input ulong MagicNumber = 12345;                                 // Unique magic number for this EA's trades
input int StopLossPoints = 20;                                   // Stop Loss in points (0 = no SL)
input int TakeProfitPoints = 30;                                 // Take Profit in points (0 = no TP)
input int Slippage = 3;                                          // Allowed slippage in points

//--- Structure to hold our relevant tick data
struct TickData
{
   datetime time; // Time of the tick
   double price;  // Price of the tick (bid or ask, we'll use mid for simplicity)
};

//--- Global array to store the recent ticks
TickData tick_history[];

//--- Global variables to manage on-chart alerts
string g_lastAlertMessage = "";
datetime g_lastAlertTime = 0;
string g_lastTradeError = "";
datetime g_lastTradeErrorTime = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Set the array as a series to easily access recent data
   ArraySetAsSeries(tick_history, true);

   //--- Clear the comment on start
   Comment("");

   //--- Safety check: warn user if trading is enabled on a live account
   if (EnableTrading && (AccountInfoInteger(ACCOUNT_TRADE_MODE) != ACCOUNT_TRADE_MODE_DEMO))
   {
      Alert("WARNING: Automated trading is ENABLED on a LIVE account for ", _Symbol, ". Please be extremely careful.");
   }

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Clean up the chart when the EA is removed
   Comment("");
   //--- Reset alert variables
   g_lastAlertMessage = "";
   g_lastAlertTime = 0;
   g_lastTradeError = "";
   g_lastTradeErrorTime = 0;
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   //--- If the terminal is not connected or trade is not allowed, do nothing
   if (!TerminalInfoInteger(TERMINAL_CONNECTED) || !TerminalInfoInteger(TERMINAL_TRADE_ALLOWED))
      return;

   //--- 1. Get the latest tick
   MqlTick last_tick;
   if (!SymbolInfoTick(_Symbol, last_tick))
      return; // Could not get tick info, exit

   //--- 2. Add the new tick to our history
   double mid_price = (last_tick.bid + last_tick.ask) / 2.0;

   int new_size = ArraySize(tick_history) + 1;
   ArrayResize(tick_history, new_size);
   tick_history[new_size - 1].time = last_tick.time;
   tick_history[new_size - 1].price = mid_price;

   //--- 3. Clean up old ticks outside our detection window
   CleanOldTicks();

   //--- 4. Calculate metrics
   int history_size = ArraySize(tick_history);

   if (history_size < 2)
   {
      if (DisplayInfo)
         Comment("Waiting for more ticks...");
      return;
   }

   double newest_price = tick_history[0].price;
   double oldest_price = tick_history[history_size - 1].price;
   double price_change_points = MathAbs(newest_price - oldest_price) / _Point;
   int tick_count = history_size;

   //--- 4.1. Determine Direction
   string direction_short = ""; // For the sentence (UP, DOWN)
   string direction_long = "";  // For the display (↑ UP, ↓ DOWN)

   if (newest_price > oldest_price)
   {
      direction_short = "UP";
      direction_long = "↑ UP";
   }
   else if (newest_price < oldest_price)
   {
      direction_short = "DOWN";
      direction_long = "↓ DOWN";
   }
   else
   {
      direction_short = "SIDEWAYS";
      direction_long = "→ SIDEWAYS";
   }

   //--- 5. Detect fast movement and trigger alert/trade logic
   bool is_fast_move = (price_change_points >= MinPriceChangePoints);

   // Cooldown for alerts/trades to prevent spamming
   static datetime last_alert_trigger_time = 0;

   if (is_fast_move && (TimeCurrent() - last_alert_trigger_time > DetectionPeriodSeconds))
   {
      //--- Format and store the alert message for on-chart display
      g_lastAlertMessage = StringFormat("!!! ALERT @ %s !!!\nFast %s Move on %s!\nChange: %.1f points in %d seconds (%d ticks)",
                                        TimeToString(TimeCurrent(), TIME_SECONDS), direction_short, _Symbol, price_change_points, DetectionPeriodSeconds, tick_count);
      g_lastAlertTime = TimeCurrent();

      //--- Trigger the standard pop-up alert
      if (AlertOnFastMove)
      {
         Alert(g_lastAlertMessage);
      }

      //--- TRADING LOGIC: Place a trade if enabled
      if (EnableTrading)
      {
         if (direction_short == "UP")
         {
            PlaceMarketOrder(ORDER_TYPE_BUY);
         }
         else if (direction_short == "DOWN")
         {
            PlaceMarketOrder(ORDER_TYPE_SELL);
         }
      }

      // Update the cooldown timer
      last_alert_trigger_time = TimeCurrent();
   }

   //--- 6. Build and display the final comment on the chart
   if (DisplayInfo)
   {
      string comment_text = "";

      //--- Add the main monitor status
      comment_text = "--- Tick Speed Monitor ---\n";
      comment_text += StringFormat("Symbol: %s | Time Window: %d seconds\n\n", _Symbol, DetectionPeriodSeconds);
      comment_text += StringFormat("Ticks in Period: %d\n", tick_count);
      comment_text += StringFormat("Price Change: %.1f points (%s)\n", price_change_points, direction_long);
      comment_text += StringFormat("Alert Threshold: %d points\n\n", MinPriceChangePoints);

      // Show trading status
      comment_text += StringFormat("Trading: %s\n", EnableTrading ? "ENABLED" : "DISABLED");

      if (is_fast_move)
      {
         comment_text += StringFormat("Status: FAST MOVEMENT (%s)", direction_long);
      }
      else
      {
         comment_text += "Status: Normal Market Activity";
      }

      //--- Add the persistent alert message if it's still recent
      if (g_lastAlertTime > 0 && (TimeCurrent() - g_lastAlertTime) <= AlertDisplayDurationSeconds)
      {
         comment_text += "\n\n========================================\n";
         comment_text += g_lastAlertMessage;
         comment_text += "\n========================================";
      }

      //--- Add trade error message if it's recent
      if (g_lastTradeErrorTime > 0 && (TimeCurrent() - g_lastTradeErrorTime) <= AlertDisplayDurationSeconds)
      {
         comment_text += "\n\n--- !!! TRADE ERROR !!! ---\n";
         comment_text += g_lastTradeError;
      }

      Comment(comment_text);
   }
}

//+------------------------------------------------------------------+
//| Function to remove ticks that are older than the detection period|
//+------------------------------------------------------------------+
void CleanOldTicks()
{
   if (ArraySize(tick_history) == 0)
      return;

   datetime cutoff_time = TimeCurrent() - DetectionPeriodSeconds;
   TickData temp_ticks[];

   for (int i = 0; i < ArraySize(tick_history); i++)
   {
      if (tick_history[i].time >= cutoff_time)
      {
         int new_size = ArraySize(temp_ticks) + 1;
         ArrayResize(temp_ticks, new_size);
         temp_ticks[new_size - 1] = tick_history[i];
      }
   }

   ArrayResize(tick_history, ArraySize(temp_ticks));
   ArrayCopy(tick_history, temp_ticks);
}

//+------------------------------------------------------------------+
//| ENHANCED Function to place a market order with SL and TP         |
//+------------------------------------------------------------------+
void PlaceMarketOrder(ENUM_ORDER_TYPE order_type)
{
   //--- 1. Pre-flight checks for common errors
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   int stopsLevel = (int)SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);

   // Check Lot Size
   if (LotSize < minLot || LotSize > maxLot)
   {
      g_lastTradeError = StringFormat("Lot Size (%.2f) is invalid for %s.\nMin: %.2f, Max: %.2f", LotSize, _Symbol, minLot, maxLot);
      g_lastTradeErrorTime = TimeCurrent();
      return;
   }
   // Check Stop Level
   if ((StopLossPoints > 0 && StopLossPoints < stopsLevel) || (TakeProfitPoints > 0 && TakeProfitPoints < stopsLevel))
   {
      g_lastTradeError = StringFormat("SL/TP distance (%d points) is less than the minimum required (%d points) for %s.", MathMax(StopLossPoints, TakeProfitPoints), stopsLevel, _Symbol);
      g_lastTradeErrorTime = TimeCurrent();
      return;
   }

   //--- 2. Prepare the trade request
   MqlTradeRequest request = {};
   MqlTradeResult result = {};

   request.action = TRADE_ACTION_DEAL;
   request.symbol = _Symbol;
   request.volume = NormalizeDouble(LotSize, 2);
   request.type = order_type;
   request.deviation = Slippage;
   request.magic = MagicNumber;
   request.comment = "FastMoveDetector";

   // --- FIX FOR "Unsupported filling mode" ---
   // Get the default filling mode allowed by the broker for this symbol.
   // This is crucial for compatibility across different brokers and symbols.
   request.type_filling = (ENUM_ORDER_TYPE_FILLING)SymbolInfoInteger(_Symbol, SYMBOL_FILLING_MODE);

   MqlTick current_tick;
   SymbolInfoTick(_Symbol, current_tick);

   if (order_type == ORDER_TYPE_BUY)
   {
      request.price = current_tick.ask;
      if (StopLossPoints > 0)
         request.sl = NormalizeDouble(request.price - StopLossPoints * _Point, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
      if (TakeProfitPoints > 0)
         request.tp = NormalizeDouble(request.price + TakeProfitPoints * _Point, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
   }
   else // ORDER_TYPE_SELL
   {
      request.price = current_tick.bid;
      if (StopLossPoints > 0)
         request.sl = NormalizeDouble(request.price + StopLossPoints * _Point, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
      if (TakeProfitPoints > 0)
         request.tp = NormalizeDouble(request.price - TakeProfitPoints * _Point, (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS));
   }

   //--- 3. Send the order
   if (!OrderSend(request, result))
   {
      g_lastTradeError = StringFormat("OrderSend FAILED!\nError Code: %d\nRequest: %s %s at %.5f",
                                      result.retcode,
                                      EnumToString(order_type),
                                      _Symbol,
                                      request.price);
      g_lastTradeErrorTime = TimeCurrent();
   }
   else if (result.retcode == TRADE_RETCODE_DONE)
   {
      g_lastTradeError = ""; // Clear previous errors on success
      PrintFormat("Order placed successfully: %s %.2f lots at %.5f, Ticket #%d", EnumToString(order_type), request.volume, result.price, result.order);
   }
}
//+------------------------------------------------------------------+