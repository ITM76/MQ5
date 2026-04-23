#include <Trade/Trade.mqh>
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpLeverage = 1.0;
static input double InpCommission = 7;

input group "Trading Hours";
input bool EnableTradingHours = true; // Enable trading hour restrictions
input int TradingStartHour = 2;       // Start trading at 02:00
input int TradingEndHour = 23;        // Stop trading at 23:00

input group "Fast Market Detection";
input int MinPriceChangePoints = 10;
input int DetectionPeriodSeconds = 5;

input group "Display & Alerts";
input bool DisplayInfo = true;              // Set to false to hide the on-chart comment
input bool AlertOnFastMove = true;          // Enable pop-up and sound alerts on fast moves
input int AlertDisplayDurationSeconds = 30; // How long to show the alert message on the chart

// Add input for max drawdown before hedging (in account currency)
input double MaxDrawdownForHedge = -100.0; // Hedge if drawdown exceeds -100

input int SRPeriod = 50; // Number of bars to calculate support/resistance

double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
int numberOfBuyPositions = 0;
int numberOfSellPositions = 0;
int currentSpreadPoints = 0;

double recoveryProfit = DBL_MIN;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;
double buyProfit = 0;
double sellProfit = 0;
double recoveryProfitPoint = DBL_MIN;
double recoveryPoint = DBL_MIN;
double buyPositionPrice = 0;
double buyStopPositionPrice = 0;
double sellPositionPrice = 0;
double sellStopPositionPrice = 0;

int pendingBuyOrders = 0;
int pendingSellOrders = 0;

double buyLastPositionPrice = 0;
double sellLastPositionPrice = 0;

double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

double tradingLots = 0;
MqlTick currentTick, previousTick;
//--- Structure to hold our relevant tick data
struct TickData
{
   datetime time; // Time of the tick
   double price;  // Price of the tick (bid or ask, we'll use mid for simplicity)
};

//--- Fast market detection variables
bool isFastMarket = false;
double currentVolatility = 0;
double priceMovementSpeed = 5;
double spreadWideningRatio = 1.0;
datetime lastFastMarketAlert = 0;

//--- input parameters
input int MAPeriod = 8;                   // Moving Average Period
input ENUM_MA_METHOD MAMethod = MODE_SMA; // Moving Average Method
input int AnglePeriod = 5;                // Period for angle calculation
input bool ShowAlerts = true;             // Show alert messages

//--- global variables
int maHandle;
double maBuffer[];
double angleBuffer[];
TickData tick_history[];
string g_lastAlertMessage = "";
datetime g_lastAlertTime = 0;
int tick_count = 0;
bool is_fast_move = false;
//--- 4.1. Determine Direction
string direction_short = ""; // For the sentence (UP, DOWN)
string direction_long = "";  // For the display (↑ UP, ↓ DOWN)
double price_change_points = 0.0;

// --- Analytics tracking variables ---
int totalTrades = 0;
int winTrades = 0;
int lossTrades = 0;
double totalProfitSum = 0;
double totalLossSum = 0;
double totalSpreadSum = 0;
int spreadSamples = 0;
int fastMarketEvents = 0;

double supportLevel = 0.0;
double resistanceLevel = 0.0;

bool hedgeActive = false;

//+------------------------------------------------------------------+
//| Check if current time is within trading hours                  |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   if (!EnableTradingHours)
      return true;

   MqlDateTime timeStruct;
   TimeCurrent(timeStruct);
   int currentHour = timeStruct.hour;

   // Check if we're between 23:00 and 02:00 (restricted period)
   if (currentHour >= 23 || currentHour < 2)
   {
      return false; // Trading not allowed
   }

   return true; // Trading allowed
}

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   maHandle = iMA(_Symbol, _Period, MAPeriod, 0, MAMethod, PRICE_CLOSE);
   if (maHandle == INVALID_HANDLE)
   {
      Print("Failed to create MA indicator handle!");
      return (INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false); // Disable grid on the chart

   //--- set arrays as series
   ArraySetAsSeries(maBuffer, true);
   ArraySetAsSeries(angleBuffer, true);

   Print("Trading hours: Allowed between 02:00-23:00, Restricted between 23:00-02:00");

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if (maHandle != INVALID_HANDLE)
      IndicatorRelease(maHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   tradingLots = InpLots;

   //--- Get current tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   //--- Check for fast market conditions FIRST
   CheckFastMarketConditions();

   //--- Get MA values
   if (CopyBuffer(maHandle, 0, 0, AnglePeriod + 2, maBuffer) < AnglePeriod + 2)
   {
      Print("Error copying MA buffer");
      return;
   }

   if (currentTick.ask > newTop)
   {
      newTop = currentTick.ask;
      direction = 1;
   }
   if (currentTick.bid < newBottom)
   {
      newBottom = currentTick.bid;
      direction = -1;
   }
   if (newBottom < currentTick.bid && PipsBetween(newBottom, currentTick.bid) >= 30 && direction == -1)
   {
      direction = 1;
      top = newTop;
      newTop = DBL_MIN;
   }

   if (newTop > currentTick.ask && PipsBetween(newTop, currentTick.ask) >= 30 && direction == 1)
   {
      direction = -1;
      bottom = newBottom;
      newBottom = DBL_MAX;
   }

   //--- Calculate current angle
   double currentAngle = CalculateAngle();

   //--- Calculate support and resistance
   CalculateSupportResistance();

   //--- Draw support and resistance lines
   DrawSupportResistance();

   //--- Display comments (include fast market info)
   DisplayAngleComments(currentAngle);

   //--- Optional: Show alerts for strong trends
   if (ShowAlerts)
   {
      CheckForAlerts(currentAngle);
   }

   currentSpreadPoints = (int)PipsBetween(currentTick.ask, currentTick.bid);
   GetStatistics();

   //--- Log drawdown info
   double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   double accountEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   double drawdown = accountEquity - accountBalance;
   static double prevDrawdown = 0;
   static double sessionMinDrawdown = 0;
   static bool sessionMinDrawdownInitialized = false;

   //--- Log drawdown info only if changed
   if (drawdown != prevDrawdown)
   {
      Print("Drawdown Info: Balance=", accountBalance, ", Equity=", accountEquity, ", Drawdown=", drawdown);
   }

   // Track session minimum drawdown
   if (!sessionMinDrawdownInitialized)
   {
      sessionMinDrawdown = drawdown;
      sessionMinDrawdownInitialized = true;
   }
   else if (drawdown < sessionMinDrawdown)
   {
      sessionMinDrawdown = drawdown;
      Print("New session minimum drawdown: ", sessionMinDrawdown);
   }

   // --- Allow trading unless drawdown is extremely close to session minimum ---
   double drawdownBuffer = 1.0; // Only pause trading if drawdown is within 1 unit of session min
   if (drawdown - sessionMinDrawdown < drawdownBuffer && drawdown < 0)
   {
      Print("Trading paused: Drawdown (", drawdown, ") is extremely close to session minimum (", sessionMinDrawdown, ").");
      prevDrawdown = drawdown;
      return;
   }

   prevDrawdown = drawdown;

   // Log tick info for diagnostics

   // Track spread for analytics
   totalSpreadSum += currentSpreadPoints;
   spreadSamples++;

   // Track fast market events
   if (is_fast_move)
      fastMarketEvents++;

   // Check trading hours before executing trades
   if (IsTradingAllowed())
   {
      Trade();
   }
   else
   {
      // Display message that trading is restricted
      static datetime lastRestrictionMessage = 0;
      if (TimeCurrent() - lastRestrictionMessage > 3600) // Show message once per hour
      {
         Print("Trading restricted: Current time is between 23:00 and 02:00");
         lastRestrictionMessage = TimeCurrent();
      }
   }

   PrintAnalytics();
}

//+------------------------------------------------------------------+
//| Check for fast market conditions                                |
//+------------------------------------------------------------------+
void CheckFastMarketConditions()
{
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
   tick_count = new_size;

   //--- 3. Clean up old ticks outside our detection window
   CleanOldTicks();

   //--- 4. Calculate metrics
   int history_size = ArraySize(tick_history);

   if (history_size < 2)
   {
      return;
   }

   double newest_price = tick_history[0].price;
   double oldest_price = tick_history[history_size - 1].price;
   price_change_points = MathAbs(newest_price - oldest_price) / _Point;
   tick_count = history_size;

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

   //--- 5. Detect fast movement and trigger alert logic
   is_fast_move = (price_change_points >= MinPriceChangePoints);

   // Cooldown for alerts to prevent spamming
   static datetime last_alert_trigger_time = 0;

   if (is_fast_move && AlertOnFastMove && (TimeCurrent() - last_alert_trigger_time > DetectionPeriodSeconds))
   {
      //--- Format and store the alert message for on-chart display
      g_lastAlertMessage = StringFormat("!!! ALERT @ %s !!!\nFast %s Move on %s!\nChange: %.1f points in %d seconds (%d ticks)",
                                        TimeToString(TimeCurrent(), TIME_SECONDS), direction_short, _Symbol, price_change_points, DetectionPeriodSeconds, tick_count);
      g_lastAlertTime = TimeCurrent();

      //--- Trigger the standard pop-up alert
      Alert(g_lastAlertMessage);

      // Update the cooldown timer
      last_alert_trigger_time = TimeCurrent();
   }

   // --- New: Alert if price does NOT change more than ±5 points in 5 seconds ---
   static datetime last_no_change_alert_time = 0;
   if (price_change_points <= 5 && (TimeCurrent() - last_no_change_alert_time > DetectionPeriodSeconds))
   {
      g_lastAlertMessage = StringFormat("!!! ALERT @ %s !!!\nPrice did NOT change more than ±5 points in %d seconds (%d ticks)",
                                        TimeToString(TimeCurrent(), TIME_SECONDS), DetectionPeriodSeconds, tick_count);
      g_lastAlertTime = TimeCurrent();
      // Only show in comments, not pop-up
      last_no_change_alert_time = TimeCurrent();
   }
}

//+------------------------------------------------------------------+
//| Calculate support and resistance                                 |
//+------------------------------------------------------------------+
void CalculateSupportResistance()
{
   int bars = MathMin(SRPeriod, Bars(_Symbol, _Period));
   if (bars < 6) // Ensure we have at least 6 bars
      return;

   double lowest = iLow(_Symbol, _Period, 5);
   double highest = iHigh(_Symbol, _Period, 5);

   // Use bars from index 5 to (SRPeriod-1)
   for (int i = 6; i < bars; i++)
   {
      double low = iLow(_Symbol, _Period, i);
      double high = iHigh(_Symbol, _Period, i);
      if (low < lowest)
         lowest = low;
      if (high > highest)
         highest = high;
   }
   supportLevel = lowest;
   resistanceLevel = highest;
}

//+------------------------------------------------------------------+
//| Draw support and resistance lines                                |
//+------------------------------------------------------------------+
void DrawSupportResistance()
{
   string supName = "SR_Support";
   string resName = "SR_Resistance";
   long chartId = ChartID();

   // Support line
   if (ObjectFind(chartId, supName) < 0)
      ObjectCreate(chartId, supName, OBJ_HLINE, 0, 0, supportLevel);
   ObjectSetDouble(chartId, supName, OBJPROP_PRICE, supportLevel);
   ObjectSetInteger(chartId, supName, OBJPROP_COLOR, clrGreen);

   // Resistance line
   if (ObjectFind(chartId, resName) < 0)
      ObjectCreate(chartId, resName, OBJ_HLINE, 0, 0, resistanceLevel);
   ObjectSetDouble(chartId, resName, OBJPROP_PRICE, resistanceLevel);
   ObjectSetInteger(chartId, resName, OBJPROP_COLOR, clrRed);
}

//+------------------------------------------------------------------+
//| Enhanced Display Comments with Fast Market Info                 |
//+------------------------------------------------------------------+
void DisplayAngleComments(double angle)
{
   string commentText = "\n\n";
   commentText += "=== 8-Period MA Angle Analysis ===\n";
   commentText += "Current MA8 Value: " + DoubleToString(maBuffer[0], _Digits) + "\n";
   commentText += "Current Angle: " + DoubleToString(angle, 2) + "°\n";
   commentText += "Trend Strength: " + GetAngleDescription(angle) + "\n";

   //--- Add the main monitor status
   commentText += "\n\n=== Tick Speed Monitor ===\n";
   commentText += StringFormat("Symbol: %s | Time Window: %d seconds\n", _Symbol, DetectionPeriodSeconds);
   commentText += StringFormat("Ticks in Period: %d\n", tick_count);
   commentText += StringFormat("Price Change: %.1f points (%s)\n", price_change_points, direction_long); // Direction added here
   commentText += StringFormat("Alert Threshold: %d points\n\n", MinPriceChangePoints);
   if (is_fast_move)
   {
      commentText += StringFormat("Status: FAST MOVEMENT (%s)", direction_long); // Direction added here
   }
   else
   {
      commentText += "Status: Normal Market Activity";
   }

   commentText += "\n\n===================================\n";
   commentText += "Buy Positions: " + IntegerToString(numberOfBuyPositions) +
                  " | Profit: " + DoubleToString(currentBuyProfit, 2) + "\n";
   commentText += "Sell Positions: " + IntegerToString(numberOfSellPositions) +
                  " | Profit: " + DoubleToString(currentSellProfit, 2) + "\n";
   commentText += "Total Profit: " + DoubleToString(currentProfit, 2) + "\n";
   commentText += "Spread: " + IntegerToString(currentSpreadPoints) + " points\n";

   //--- Add trading hours status
   commentText += "\n=== Trading Hours ===\n";
   if (EnableTradingHours)
   {
      if (IsTradingAllowed())
      {
         commentText += "Status: ✅ Trading ALLOWED (02:00-23:00)\n";
      }
      else
      {
         commentText += "Status: ⛔ Trading RESTRICTED (23:00-02:00)\n";
      }
   }
   else
   {
      commentText += "Status: Trading hours disabled\n";
   }

   // Add historical angle context
   if (ArraySize(maBuffer) >= 3)
   {
      commentText += "Previous MA: " + DoubleToString(maBuffer[1], _Digits) + "\n";
      commentText += "MA Direction: " + (maBuffer[0] > maBuffer[1] ? "UP" : "DOWN") + "\n";
   }

   commentText += "Time: " + TimeToString(TimeCurrent()) + "\n";

   //--- Add the persistent alert message if it's still recent
   if (g_lastAlertTime > 0 && (TimeCurrent() - g_lastAlertTime) <= AlertDisplayDurationSeconds)
   {
      commentText += "\n\n========================================\n";
      commentText += g_lastAlertMessage;
      commentText += "\n========================================";
   }

   commentText += "Support: " + DoubleToString(supportLevel, _Digits) + "\n";
   commentText += "Resistance: " + DoubleToString(resistanceLevel, _Digits) + "\n";

   Comment(commentText);
}

//+------------------------------------------------------------------+
//| Get descriptive text for angle                                   |
//+------------------------------------------------------------------+
string GetAngleDescription(double angle)
{
   if (angle > 45)
      return "🚀 STRONG UPTREND";
   if (angle > 20)
      return "📈 UPTREND";
   if (angle > 5)
      return "↗️ SLIGHT UPTREND";
   if (angle > -5)
      return "➡️ FLAT/RANGING";
   if (angle > -20)
      return "↘️ SLIGHT DOWNTREND";
   if (angle > -45)
      return "📉 DOWNTREND";
   return "🔻 STRONG DOWNTREND";
}

//+------------------------------------------------------------------+
//| Check for alerts based on angle                                  |
//+------------------------------------------------------------------+
void CheckForAlerts(double angle)
{
   static double lastAlertAngle = 0;
   static datetime lastAlertTime = 0;

   // Only alert once per significant change or every hour
   if (TimeCurrent() - lastAlertTime < 3600) // 1 hour cooldown
      return;

   if ((angle > 45 && lastAlertAngle <= 45) ||
       (angle < -45 && lastAlertAngle >= -45))
   {
      string message = "STRONG TREND ALERT: MA8 Angle at " + DoubleToString(angle, 2) + "° - " + GetAngleDescription(angle);
      Alert(message);
      lastAlertAngle = angle;
      lastAlertTime = TimeCurrent();
   }
   else if ((angle > 20 && lastAlertAngle <= 20) ||
            (angle < -20 && lastAlertAngle >= -20))
   {
      string message = "TREND CHANGE: MA8 Angle at " + DoubleToString(angle, 2) + "° - " + GetAngleDescription(angle);
      Alert(message);
      lastAlertAngle = angle;
      lastAlertTime = TimeCurrent();
   }
}

//+------------------------------------------------------------------+
//| Get statistics                                                   |
//+------------------------------------------------------------------+
void GetStatistics()
{
   currentBuyProfit = 0;
   currentSellProfit = 0;
   numberOfBuyPositions = 0;
   numberOfSellPositions = 0;
   currentProfit = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         string symbol = posInfo.Symbol();
         if (symbol == _Symbol && posInfo.Magic() == InpMagicnumber)
         {
            // Calculate total profit for the current symbol and magic number
            int positionType = (int)PositionGetInteger(POSITION_TYPE);
            if (positionType == POSITION_TYPE_BUY)
            {
               currentBuyProfit += PositionGetDouble(POSITION_PROFIT);
               numberOfBuyPositions++;
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSellProfit += PositionGetDouble(POSITION_PROFIT);
               numberOfSellPositions++;
            }
         }
      }
   }
   currentProfit = currentBuyProfit + currentSellProfit;
   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   currentBuyProfitMin = MathMin(currentBuyProfitMin, currentBuyProfit);
   currentSellProfitMin = MathMin(currentSellProfitMin, currentSellProfit);

   // Count pending orders
   for (int i = 0; i < OrdersTotal(); i++)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol &&
             (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber))
         {
            ENUM_ORDER_TYPE orderType = ordInfo.OrderType();
            if (orderType == ORDER_TYPE_BUY_LIMIT || orderType == ORDER_TYPE_BUY_STOP)
               pendingBuyOrders++;
            else if (orderType == ORDER_TYPE_SELL_LIMIT || orderType == ORDER_TYPE_SELL_STOP)
               pendingSellOrders++;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate pips between two prices                                |
//+------------------------------------------------------------------+
double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return MathAbs(pipsDifference);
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
                     Print("Closed BUY position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  else
                     Print("Failed to close BUY position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                     Print("Closed SELL position: TradeID=", ticket, ", Volume=", volume, ", Profit=", posProfit, ", Drawdown=", posDrawdown);
                  else
                     Print("Failed to close SELL position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
   }
   else if (tradeType == "buyStop" || tradeType == "sellStop")
   {
      int orderType = (tradeType == "buyStop") ? ORDER_TYPE_BUY_STOP : ORDER_TYPE_SELL_STOP;
      for (int i = OrdersTotal() - 1; i >= 0; i--)
      {
         if (ordInfo.SelectByIndex(i))
         {
            ENUM_ORDER_TYPE currentOrderType = ordInfo.OrderType();
            if (ordInfo.Symbol() == _Symbol &&
                (InpMagicnumber == 0 || ordInfo.Magic() == InpMagicnumber) &&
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

//+------------------------------------------------------------------+
//| Close specific number of orders by type                         |
//+------------------------------------------------------------------+
void CloseOrdersOfTypeByNumber(string tradeType, int numberToClose)
{
   int orderType = (tradeType == "buy") ? POSITION_TYPE_BUY : POSITION_TYPE_SELL;
   int closedCount = 0;
   for (int i = PositionsTotal() - 1; i >= 0 && closedCount < numberToClose; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         int positionType = (int)PositionGetInteger(POSITION_TYPE);
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber && positionType == orderType)
         {
            ulong ticket = posInfo.Ticket();
            if (orderType == POSITION_TYPE_BUY)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed BUY position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close BUY position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
            else if (orderType == POSITION_TYPE_SELL)
            {
               if (trade.PositionClose(ticket))
               {
                  Print("Closed SELL position: ", ticket);
                  closedCount++;
               }
               else
                  Print("Failed to close SELL position: ", ticket, " - ", trade.ResultRetcodeDescription());
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate MA angle                                               |
//+------------------------------------------------------------------+
double CalculateAngle()
{
   if (ArraySize(maBuffer) < AnglePeriod + 1)
      return 0;

   double currentMA = maBuffer[0];
   double previousMA = maBuffer[AnglePeriod];

   if (previousMA == 0)
      return 0;

   // Calculate percentage change over the period
   double percentageChange = ((currentMA - previousMA) / previousMA) * 100;

   // Convert to angle (approximate - 1% change ≈ 1 degree)
   // You can adjust this multiplier based on your preference
   double angle = percentageChange * 10.0; // Increased multiplier for better sensitivity

   return angle * 100;
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0)
{
   // Check trading hours before executing any trade
   if (!IsTradingAllowed())
   {
      Print("Trade blocked: Trading restricted between 23:00-02:00");
      return;
   }

   int maxAllowedSpread = (int)(SymbolInfoInteger(_Symbol, SYMBOL_SPREAD) * 3);
   if (currentSpreadPoints > maxAllowedSpread)
   {
      Print("Trade blocked - Spread too wide: ", currentSpreadPoints, " points");
      return;
   }

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, 0, 0))
      {
         buyPositionPrice = currentTick.ask;
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", tradingLots);
         // Track profit for analytics
         if (PositionSelectByTicket(tradeId))
            TrackTradeResult(PositionGetDouble(POSITION_PROFIT));
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, 0, 0))
      {
         sellPositionPrice = currentTick.bid;
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", tradingLots);
         // Track profit for analytics
         if (PositionSelectByTicket(tradeId))
            TrackTradeResult(PositionGetDouble(POSITION_PROFIT));
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(tradingLots, price, _Symbol, 0, 0))
      {
         buyStopPositionPrice = price;
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(tradingLots, price, _Symbol, 0, 0))
      {
         sellStopPositionPrice = price;
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", tradingLots);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute SellStop order: ", trade.ResultRetcodeDescription());
      }
   }
   Print("ExecuteTrade: tradeType=", tradeType, ", TradeID=", tradeId, ", CurrentDrawdown=", AccountInfoDouble(ACCOUNT_EQUITY) - AccountInfoDouble(ACCOUNT_BALANCE));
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

//+------------------------------------------------------------------+
//| Track trade results for analytics                                |
//+------------------------------------------------------------------+
void TrackTradeResult(double profit)
{
   totalTrades++;
   if (profit > 0)
   {
      winTrades++;
      totalProfitSum += profit;
   }
   else
   {
      lossTrades++;
      totalLossSum += profit;
   }
}

//+------------------------------------------------------------------+
//| Print analytics for code improvement                             |
//+------------------------------------------------------------------+
void PrintAnalytics()
{
   double avgProfit = winTrades > 0 ? totalProfitSum / winTrades : 0;
   double avgLoss = lossTrades > 0 ? totalLossSum / lossTrades : 0;
   double winRate = totalTrades > 0 ? (double)winTrades / totalTrades * 100.0 : 0;
   double avgSpread = spreadSamples > 0 ? totalSpreadSum / spreadSamples : 0;

   Print("=== Analytics ===");
   Print("Total Trades: ", totalTrades, " | Wins: ", winTrades, " | Losses: ", lossTrades, " | Win Rate: ", DoubleToString(winRate, 2), "%");
   Print("Avg Profit: ", DoubleToString(avgProfit, 2), " | Avg Loss: ", DoubleToString(avgLoss, 2));
   Print("Avg Spread: ", DoubleToString(avgSpread, 2), " points");
   Print("Fast Market Events: ", fastMarketEvents);
}

//+------------------------------------------------------------------+
//| Trading logic                                                    |
//+------------------------------------------------------------------+
void Trade()
{
   // First check if trading is allowed based on time
   if (!IsTradingAllowed())
   {
      return;
   }

   if (currentSpreadPoints > 10 && numberOfBuyPositions + numberOfSellPositions == 0)
   {
      Print("Trade: Spread too high (", currentSpreadPoints, "), no open positions. Skipping trade.");
      return;
   }

   double currentAngle = CalculateAngle();
   double currentMA = maBuffer[1];

   // Avoid trading in flat/ranging conditions
   if (currentAngle > -5 && currentAngle < 5 && numberOfBuyPositions + numberOfSellPositions == 0)
   {
      Print("Trade: MA angle flat/ranging, skipping new trades.");
      return;
   }

   // Require both MA angle and fast market confirmation for new trades
   if (numberOfBuyPositions == 0 && numberOfSellPositions == 0)
   {
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < currentMA && currentMA > currentTick.ask &&
          PipsBetween(currentMA, currentTick.ask) > 30 && currentAngle < -20 && is_fast_move)
      {
         Print("Trade Decision: Execute SELL. Reason: iClose < MA, MA > ask, pips > 30, angle < -20, fast move detected");
         ExecuteTrade("sell");
         currentSellProfitMax = DBL_MIN;
         return;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > currentMA && currentMA > currentTick.bid &&
          PipsBetween(currentMA, currentTick.bid) > 30 && currentAngle > 20 && is_fast_move)
      {
         Print("Trade Decision: Execute BUY. Reason: iClose > MA, MA > bid, pips > 30, angle > 20, fast move detected");
         ExecuteTrade("buy");
         currentBuyProfitMax = DBL_MIN;
         return;
      }
   }

   // Only close positions if profit exceeds a threshold
   double minProfitToClose = 20 * InpLots * InpLeverage;
   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 &&
       currentBuyProfitMax > currentBuyProfit &&
       (currentBuyProfitMax - currentBuyProfit >= minProfitToClose) &&
       currentBuyProfit > minProfitToClose)
   {
      Print("Trade: Closing BUY positions. Profit target reached: ", currentBuyProfit);
      CloseAllOrdersOfType("buy");
      ExecuteTrade("sell"); // Open a SELL after closing BUYs
      hedgeActive = false;
      recoveryProfitPoint = DBL_MIN;
      return;
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 &&
       currentSellProfitMax > currentSellProfit &&
       (currentSellProfitMax - currentSellProfit >= minProfitToClose) &&
       currentSellProfit > minProfitToClose)
   {
      Print("Trade: Closing SELL positions. Profit target reached: ", currentSellProfit);
      CloseAllOrdersOfType("sell");
      ExecuteTrade("buy"); // Open a BUY after closing SELLs
      hedgeActive = false;
      recoveryProfitPoint = DBL_MIN;
      return;
   }

   if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 &&
       (currentBuyProfit < -(20 * InpLots * InpLeverage) && currentBuyProfit > -(50 * InpLots * InpLeverage)) && hedgeActive == false)
   {
      Print("Trade: Closing BUY positions due to drawdown: ", currentBuyProfit);
      ExecuteTrade("sell");
      hedgeActive = true;
      return;
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 &&
       (currentSellProfit < -(20 * InpLots * InpLeverage) && currentSellProfit > -(50 * InpLots * InpLeverage)) && hedgeActive == false)
   {
      Print("Trade: Closing SELL positions due to drawdown: ", currentSellProfit);
      ExecuteTrade("buy");
      hedgeActive = true;
      return;
   }

   if (numberOfBuyPositions > 0 && numberOfSellPositions > 0 &&
       currentBuyProfit < -(100 * InpLots * InpLeverage) && currentBuyProfit > -(120 * InpLots * InpLeverage))
   {
      Print("Trade: Closing BUY positions due to drawdown: ", currentBuyProfit);
      CloseAllOrdersOfType("sell");
      recoveryProfitPoint = currentBuyProfit;
      return;
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions > 0 &&
       currentSellProfit < -(100 * InpLots * InpLeverage) && currentSellProfit > -(120 * InpLots * InpLeverage))
   {
      Print("Trade: Closing SELL positions due to drawdown: ", currentSellProfit);
      CloseAllOrdersOfType("buy");
      recoveryProfitPoint = currentSellProfit;
      return;
   }

   /*if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 &&
       recoveryProfitPoint != DBL_MIN && hedgeActive == true && recoveryProfitPoint < currentBuyProfit && MathAbs(recoveryProfitPoint - currentBuyProfit) > 50)
   {
      Print("Trade: Closing BUY positions due to drawdown: ", currentBuyProfit);
      // CloseAllOrdersOfType("buy");
      ExecuteTrade("sell");
      // hedgeActive = false;
      recoveryProfitPoint = DBL_MIN;
      return;
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 &&
       recoveryProfitPoint != DBL_MIN && recoveryProfitPoint < currentSellProfit && MathAbs(recoveryProfitPoint - currentSellProfit) > 50 && hedgeActive == true)
   {
      Print("Trade: Closing SELL positions due to drawdown: ", currentSellProfit);
      // CloseAllOrdersOfType("sell");
      ExecuteTrade("buy");
      // hedgeActive = false;
      recoveryProfitPoint = DBL_MIN;
      return;
   }*/

   /*if (numberOfBuyPositions > 0 && numberOfSellPositions == 0 &&
       (currentBuyProfit < -(150 * InpLots * InpLeverage) && currentBuyProfit > -(170 * InpLots * InpLeverage)) && hedgeActive == true)
   {
      Print("=================================================: ", currentBuyProfit);
      ExecuteTrade("sell");
      CloseAllOrdersOfType("buy");
      hedgeActive = false;
      return;
   }
   if (numberOfSellPositions > 0 && numberOfBuyPositions == 0 &&
       (currentSellProfit < -(150 * InpLots * InpLeverage) && currentSellProfit > -(170 * InpLots * InpLeverage)) && hedgeActive == true)
   {
      Print("=================================================: ", currentSellProfit);
      ExecuteTrade("buy");
      CloseAllOrdersOfType("sell");
      hedgeActive = false;
      return;
   }*/

   // ...existing code for recovery logic...
}