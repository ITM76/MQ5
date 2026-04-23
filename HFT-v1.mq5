//--- Includes
#include <Arrays/ArrayDouble.mqh>
#include <Math/Alglib/alglib.mqh> // For mathematical functions
#include <Trade/Trade.mqh>

CPositionInfo posInfo;
CTrade trade;

input long InpMagicnumber = 123456; // Maximum allowed spread
input double Mom_LotSize = 0.01;
static input double InpCommission = 0.03; // Commission per lot

//--- Input parameters
input int TickWindow = 3;              // Number of ticks to analyze
input double MinTickDistance = 0.0001; // Minimum tick distance to consider as movement
input bool ShowAlert = true;           // Show alerts when direction changes

//--- Global variables
MqlTick lastTicks[10];          // Array to store last ticks (fixed size)
int tickCounter = 0;            // Counter for ticks
double directionStrength = 0.0; // Strength of current direction
int currentDirection = 0;       // Current direction: 1=up, -1=down, 0=neutral
datetime lastAlertTime = 0;     // Last alert time
double lastBidPrice = 0;        // Last bid price

//--- Direction constants
#define DIRECTION_BULLISH 1
#define DIRECTION_BEARISH -1
#define DIRECTION_NEUTRAL 0
#define DIRECTION_SIDEWAYS 2

//--- Input parameters
input int ATR_Period = 14;                            // ATR Period
input double ATR_Threshold = 0.0020;                  // ATR Threshold (0.2%)
input int BB_Period = 20;                             // Bollinger Bands Period
input double BB_Deviation = 2.0;                      // Bollinger Bands Deviation
input double BB_Width_Threshold = 0.015;              // BB Width Threshold (1.5%)
input int Price_Change_Period = 5;                    // Price Change Period (bars)
input double Price_Change_Threshold = 1.0;            // Price Change Threshold (%)
input ENUM_APPLIED_PRICE Applied_Price = PRICE_CLOSE; // Applied Price

//--- Indicator buffers
double atrBuffer[];
double bbWidthBuffer[];
double signalBuffer[];

//--- Global variables
int atrHandle;
int bbHandle;
double bbUpperBuffer[];
double bbLowerBuffer[];
double bbMiddleBuffer[];

datetime dayStart;
double dayValue = 0.0;
double dayValuePrev = DBL_MIN;
double buyProfit = 0.0;
double sellProfit = 0.0;
int buyOrders = 0;
int sellOrders = 0;
string selectedOrderType = "";
MqlTick currentTick, previousTick;
int currentSpreadPoints = 0;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   //--- Initialize indicator buffers
   SetIndexBuffer(0, atrBuffer, INDICATOR_DATA);
   SetIndexBuffer(1, bbWidthBuffer, INDICATOR_DATA);
   SetIndexBuffer(2, signalBuffer, INDICATOR_DATA);

   //--- Set indicator labels
   PlotIndexSetString(0, PLOT_LABEL, "ATR Volatility (" + (string)(ATR_Threshold * 100) + "%)");
   PlotIndexSetString(1, PLOT_LABEL, "BB Width (" + (string)(BB_Width_Threshold * 100) + "%)");
   PlotIndexSetString(2, PLOT_LABEL, "Volatility Signal");

   //--- Get handles for indicators
   atrHandle = iATR(_Symbol, _Period, ATR_Period);
   bbHandle = iBands(_Symbol, _Period, BB_Period, 0, BB_Deviation, Applied_Price);

   //--- Check if handles are valid
   if (atrHandle == INVALID_HANDLE || bbHandle == INVALID_HANDLE)
   {
      Print("Failed to create indicator handles");
      return INIT_FAILED;
   }

   //--- Set buffers for Bollinger Bands
   ArraySetAsSeries(bbUpperBuffer, true);
   ArraySetAsSeries(bbLowerBuffer, true);
   ArraySetAsSeries(bbMiddleBuffer, true);

   //--- Set indicator window
   IndicatorSetInteger(INDICATOR_DIGITS, 4);
   IndicatorSetString(INDICATOR_SHORTNAME, "Volatility Detector");

   //-------------------------------------------------------------------------
   //--- Initialize tick array manually
   InitializeTickArray();

   //--- Set up timer for periodic analysis (every 100ms)
   EventSetMillisecondTimer(100);

   //--- Create chart objects for display
   CreateDisplayObjects();

   return (INIT_SUCCEEDED);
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

//---------------------------------------------------------------------------
//+------------------------------------------------------------------+
//| Custom indicator iteration function                              |
//+------------------------------------------------------------------+
int OnCalculate(const int rates_total,
                const int prev_calculated,
                const datetime &time[],
                const double &open[],
                const double &high[],
                const double &low[],
                const double &close[],
                const long &tick_volume[],
                const long &volume[],
                const int &spread[])
{
   //--- Check if we have enough data
   if (rates_total < MathMax(ATR_Period, BB_Period) + 10)
      return 0;

   //--- Set array as series
   ArraySetAsSeries(close, true);
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(atrBuffer, true);
   ArraySetAsSeries(bbWidthBuffer, true);
   ArraySetAsSeries(signalBuffer, true);

   //--- Calculate start position
   int start;
   if (prev_calculated == 0)
      start = MathMax(ATR_Period, BB_Period);
   else
      start = prev_calculated - 1;

   //--- Copy indicator values
   double atrValues[];
   ArraySetAsSeries(atrValues, true);
   if (CopyBuffer(atrHandle, 0, 0, rates_total - start, atrValues) <= 0)
      return 0;

   if (CopyBuffer(bbHandle, 1, 0, rates_total - start, bbUpperBuffer) <= 0)
      return 0;
   if (CopyBuffer(bbHandle, 2, 0, rates_total - start, bbLowerBuffer) <= 0)
      return 0;
   if (CopyBuffer(bbHandle, 0, 0, rates_total - start, bbMiddleBuffer) <= 0)
      return 0;

   //--- Main calculation loop
   for (int i = start; i < rates_total && !IsStopped(); i++)
   {
      //--- Calculate ATR-based volatility
      double currentATR = atrValues[rates_total - 1 - i];
      double atrPercent = (currentATR / close[i]) * 100.0;
      atrBuffer[i] = atrPercent;

      //--- Calculate Bollinger Bands width
      double bbWidth = 0;
      if (bbMiddleBuffer[rates_total - 1 - i] > 0)
      {
         bbWidth = ((bbUpperBuffer[rates_total - 1 - i] - bbLowerBuffer[rates_total - 1 - i]) /
                    bbMiddleBuffer[rates_total - 1 - i]) *
                   100.0;
      }
      bbWidthBuffer[i] = bbWidth;

      //--- Calculate price change percentage
      double priceChangePercent = 0;
      if (i >= Price_Change_Period)
      {
         priceChangePercent = MathAbs((close[i] - close[i - Price_Change_Period]) / close[i - Price_Change_Period]) * 100.0;
      }

      //--- Generate volatility signal (1 = volatile, 0 = not volatile)
      bool atrCondition = atrPercent >= (ATR_Threshold * 100);
      bool bbCondition = bbWidth >= (BB_Width_Threshold * 100);
      bool priceCondition = priceChangePercent >= Price_Change_Threshold;

      //--- Signal is 1 if any two conditions are met
      int signal = 0;
      int conditionCount = (atrCondition ? 1 : 0) + (bbCondition ? 1 : 0) + (priceCondition ? 1 : 0);
      if (conditionCount >= 2)
         signal = 1;

      signalBuffer[i] = signal;

      //--- Alert on new volatile bar
      if (signal == 1 && i == rates_total - 1 && prev_calculated > 0)
      {
         Alert("High Volatility Detected on ", _Symbol, " ", EnumToString(_Period));
         Print("ATR: ", DoubleToString(atrPercent, 2), "%, ",
               "BB Width: ", DoubleToString(bbWidth, 2), "%, ",
               "Price Change: ", DoubleToString(priceChangePercent, 2), "%");
      }
   }

   return rates_total;
}

//+------------------------------------------------------------------+
//| Expert Advisor function to check volatility (can be used in EA)  |
//+------------------------------------------------------------------+
bool IsMarketVolatile(int lookbackBars = 20)
{
   //--- Check multiple volatility conditions
   double atrPercent = GetATRPercent(ATR_Period);
   double bbWidth = GetBBWidth(BB_Period, BB_Deviation);
   double priceChange = GetPriceChangePercent(lookbackBars);

   //--- Conditions
   bool atrCondition = atrPercent >= (ATR_Threshold * 100);
   bool bbCondition = bbWidth >= (BB_Width_Threshold * 100);
   bool priceCondition = priceChange >= Price_Change_Threshold;

   //--- Return true if at least two conditions are met
   int conditionCount = (atrCondition ? 1 : 0) + (bbCondition ? 1 : 0) + (priceCondition ? 1 : 0);
   return conditionCount >= 2;
}

//+------------------------------------------------------------------+
//| Helper function: Get ATR as percentage of price                  |
//+------------------------------------------------------------------+
double GetATRPercent(int period)
{
   double atrArray[];
   double closeArray[];

   CopyBuffer(atrHandle, 0, 0, 1, atrArray);
   CopyClose(_Symbol, _Period, 0, 1, closeArray);

   if (ArraySize(atrArray) > 0 && ArraySize(closeArray) > 0 && closeArray[0] > 0)
      return (atrArray[0] / closeArray[0]) * 100.0;

   return 0.0;
}

//+------------------------------------------------------------------+
//| Helper function: Get Bollinger Bands width                       |
//+------------------------------------------------------------------+
double GetBBWidth(int period, double deviation)
{
   double upperArray[], lowerArray[], middleArray[];

   CopyBuffer(bbHandle, 1, 0, 1, upperArray);
   CopyBuffer(bbHandle, 2, 0, 1, lowerArray);
   CopyBuffer(bbHandle, 0, 0, 1, middleArray);

   if (ArraySize(upperArray) > 0 && ArraySize(lowerArray) > 0 &&
       ArraySize(middleArray) > 0 && middleArray[0] > 0)
      return ((upperArray[0] - lowerArray[0]) / middleArray[0]) * 100.0;

   return 0.0;
}

//+------------------------------------------------------------------+
//| Helper function: Get price change percentage                     |
//+------------------------------------------------------------------+
double GetPriceChangePercent(int bars)
{
   double closeArray[];
   if (CopyClose(_Symbol, _Period, 0, bars + 1, closeArray) >= bars + 1)
   {
      double change = MathAbs((closeArray[0] - closeArray[bars]) / closeArray[bars]) * 100.0;
      return change;
   }
   return 0.0;
}

//------------------------------------------------------------------------------

//+------------------------------------------------------------------+
//| Initialize tick array                                            |
//+------------------------------------------------------------------+
void InitializeTickArray()
{
   // Manually initialize each element of the MqlTick array
   for (int i = 0; i < 10; i++)
   {
      lastTicks[i].time = 0;
      lastTicks[i].bid = 0.0;
      lastTicks[i].ask = 0.0;
      lastTicks[i].last = 0.0;
      lastTicks[i].volume = 0;
      lastTicks[i].time_msc = 0;
      lastTicks[i].flags = 0;
      lastTicks[i].volume_real = 0.0;
   }
   tickCounter = 0;
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Remove timer
   EventKillTimer();

   //--- Remove chart objects
   RemoveDisplayObjects();
}

//+------------------------------------------------------------------+
//| Create display objects                                           |
//+------------------------------------------------------------------+
void CreateDisplayObjects()
{
   //--- Create direction label
   ObjectCreate(0, "DirectionLabel", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "DirectionLabel", OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, "DirectionLabel", OBJPROP_XDISTANCE, 20);
   ObjectSetInteger(0, "DirectionLabel", OBJPROP_YDISTANCE, 50);
   ObjectSetInteger(0, "DirectionLabel", OBJPROP_FONTSIZE, 12);
   ObjectSetString(0, "DirectionLabel", OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, "DirectionLabel", OBJPROP_COLOR, clrGray);
   ObjectSetString(0, "DirectionLabel", OBJPROP_TEXT, "Direction: Waiting...");

   //--- Create strength label
   ObjectCreate(0, "StrengthLabel", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "StrengthLabel", OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, "StrengthLabel", OBJPROP_XDISTANCE, 20);
   ObjectSetInteger(0, "StrengthLabel", OBJPROP_YDISTANCE, 70);
   ObjectSetInteger(0, "StrengthLabel", OBJPROP_FONTSIZE, 10);
   ObjectSetString(0, "StrengthLabel", OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, "StrengthLabel", OBJPROP_COLOR, clrGray);
   ObjectSetString(0, "StrengthLabel", OBJPROP_TEXT, "Strength: 0.0%");

   //--- Create price label
   ObjectCreate(0, "PriceLabel", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "PriceLabel", OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, "PriceLabel", OBJPROP_XDISTANCE, 20);
   ObjectSetInteger(0, "PriceLabel", OBJPROP_YDISTANCE, 90);
   ObjectSetInteger(0, "PriceLabel", OBJPROP_FONTSIZE, 10);
   ObjectSetString(0, "PriceLabel", OBJPROP_FONT, "Arial");
   ObjectSetInteger(0, "PriceLabel", OBJPROP_COLOR, clrGray);
   ObjectSetString(0, "PriceLabel", OBJPROP_TEXT, "Last Bid: ---");
}

//+------------------------------------------------------------------+
//| Remove display objects                                           |
//+------------------------------------------------------------------+
void RemoveDisplayObjects()
{
   ObjectDelete(0, "DirectionLabel");
   ObjectDelete(0, "StrengthLabel");
   ObjectDelete(0, "PriceLabel");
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
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   currentSpreadPoints = (int)PipsBetween(currentTick.ask, currentTick.bid);

   //--- Get current tick
   MqlTick currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get tick data");
      return;
   }

   //--- Store the tick
   StoreTick(currentTick);

   //--- Analyze direction if we have enough ticks
   if (tickCounter >= TickWindow)
   {
      AnalyzeTickDirection();
      DisplayDirectionOnChart();
   }

   Comment("");
   if (IsMarketVolatile())
   {
      // Market is volatile - adjust your strategy
      // Example: widen stop loss, reduce position size
      Comment("Market is volatile - adjusting strategy");
   }
   UpdateDayValue();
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
//| Timer function                                                   |
//+------------------------------------------------------------------+
void OnTimer()
{
   //--- Update display periodically
   if (tickCounter >= TickWindow)
   {
      DisplayDirectionOnChart();
   }
}

//+------------------------------------------------------------------+
//| Store tick in array                                              |
//+------------------------------------------------------------------+
void StoreTick(MqlTick &tick)
{
   //--- Ensure we don't exceed array bounds
   int arraySize = ArraySize(lastTicks);

   //--- Shift array if we have enough ticks
   if (tickCounter >= arraySize)
   {
      for (int i = 0; i < arraySize - 1; i++)
      {
         lastTicks[i] = lastTicks[i + 1];
      }
      lastTicks[arraySize - 1] = tick;
   }
   else
   {
      lastTicks[tickCounter] = tick;
      tickCounter++;
   }

   lastBidPrice = tick.bid;
}

//+------------------------------------------------------------------+
//| Analyze tick direction                                           |
//+------------------------------------------------------------------+
void AnalyzeTickDirection()
{
   if (tickCounter < TickWindow)
      return;

   //--- Calculate price changes
   double totalChange = 0;
   double totalAbsChange = 0;
   int validChanges = 0;

   for (int i = 0; i < TickWindow - 1; i++)
   {
      // Ensure we don't exceed array bounds
      if (i + 1 >= tickCounter)
         break;

      double change = lastTicks[i + 1].bid - lastTicks[i].bid;

      // Only consider if change is above minimum threshold
      if (MathAbs(change) >= MinTickDistance)
      {
         totalChange += change;
         totalAbsChange += MathAbs(change);
         validChanges++;
      }
   }

   //--- If no valid changes, set neutral
   if (validChanges == 0)
   {
      currentDirection = DIRECTION_NEUTRAL;
      directionStrength = 0.0;
      return;
   }

   //--- Calculate average change
   double avgChange = totalChange / validChanges;
   double avgAbsChange = totalAbsChange / validChanges;

   //--- Calculate direction strength (0-1)
   if (avgAbsChange > 0)
   {
      directionStrength = MathMin(MathAbs(avgChange) / avgAbsChange, 1.0);
   }
   else
   {
      directionStrength = 0.0;
   }

   //--- Determine direction
   if (avgChange > MinTickDistance)
   {
      currentDirection = DIRECTION_BULLISH;
   }
   else if (avgChange < -MinTickDistance)
   {
      currentDirection = DIRECTION_BEARISH;
   }
   else
   {
      currentDirection = DIRECTION_NEUTRAL;
      directionStrength = 0.0;
   }

   //--- Check for sideways movement
   if (currentDirection != DIRECTION_NEUTRAL && directionStrength < 0.3)
   {
      currentDirection = DIRECTION_SIDEWAYS;
   }

   //--- Send alert if direction changed and enough time passed
   if (ShowAlert && (TimeCurrent() - lastAlertTime) >= 1)
   {
      string alertMsg = "";
      bool sendAlert = false;

      if (currentDirection == DIRECTION_BULLISH && directionStrength > 0.7)
      {
         alertMsg = StringFormat("%s: Strong Bullish Move (%.1f%%)", _Symbol, directionStrength * 100);
         sendAlert = true;
      }
      else if (currentDirection == DIRECTION_BEARISH && directionStrength > 0.7)
      {
         alertMsg = StringFormat("%s: Strong Bearish Move (%.1f%%)", _Symbol, directionStrength * 100);
         sendAlert = true;
      }

      if (sendAlert)
      {
         Alert(alertMsg);
         lastAlertTime = TimeCurrent();
      }
   }
}

//+------------------------------------------------------------------+
//| Execute trade                                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(string tradeType, double price = 0.0)
{
   // Check trading hours before executing any trade

   ulong tradeId = 0;

   if (tradeType == "buy")
   {
      if (trade.Buy(Mom_LotSize, _Symbol, currentTick.ask, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Buy order executed successfully. TradeID=", tradeId, ", Price=", currentTick.ask, ", Lots=", Mom_LotSize);
      }
      else
      {
         Print("Failed to execute buy order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sell")
   {
      if (trade.Sell(Mom_LotSize, _Symbol, currentTick.bid, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("Sell order executed successfully. TradeID=", tradeId, ", Price=", currentTick.bid, ", Lots=", Mom_LotSize);
      }
      else
      {
         Print("Failed to execute sell order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "buyStop")
   {
      if (trade.BuyStop(Mom_LotSize, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("BuyStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", Mom_LotSize);
         // No analytics for pending orders
      }
      else
      {
         Print("Failed to execute BuyStop order: ", trade.ResultRetcodeDescription());
      }
   }
   else if (tradeType == "sellStop")
   {
      if (trade.SellStop(Mom_LotSize, price, _Symbol, 0, 0))
      {
         tradeId = trade.ResultOrder();
         Print("SellStop order executed successfully. TradeID=", tradeId, ", Price=", DoubleToString(price), ", Lots=", Mom_LotSize);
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
//| Display direction on chart                                       |
//+------------------------------------------------------------------+
void DisplayDirectionOnChart()
{
   //--- Determine direction text and color
   string directionText = "";
   color textColor = clrGray;
   string strengthText = "";

   if (currentDirection == DIRECTION_BULLISH)
   {
      directionText = "BULLISH";
      textColor = clrLime;
      strengthText = StringFormat("Strength: %.1f%%", directionStrength * 100);
   }
   else if (currentDirection == DIRECTION_BEARISH)
   {
      directionText = "BEARISH";
      textColor = clrRed;
      strengthText = StringFormat("Strength: %.1f%%", directionStrength * 100);
   }
   else if (currentDirection == DIRECTION_SIDEWAYS)
   {
      directionText = "SIDEWAYS/CHOP";
      textColor = clrYellow;
      strengthText = StringFormat("Strength: %.1f%%", directionStrength * 100);
   }
   else
   {
      directionText = "NEUTRAL";
      textColor = clrGray;
      strengthText = "Strength: 0.0%";
   }

   //--- Add additional information
   if (tickCounter >= TickWindow)
   {
      // Calculate recent volatility
      double priceRange = 0;
      double minPrice = lastTicks[0].bid;
      double maxPrice = lastTicks[0].bid;

      for (int i = 1; i < MathMin(TickWindow, tickCounter); i++)
      {
         if (lastTicks[i].bid < minPrice)
            minPrice = lastTicks[i].bid;
         if (lastTicks[i].bid > maxPrice)
            maxPrice = lastTicks[i].bid;
      }

      priceRange = maxPrice - minPrice;

      // Update direction label
      ObjectSetString(0, "DirectionLabel", OBJPROP_TEXT,
                      StringFormat("Direction: %s", directionText));
      ObjectSetInteger(0, "DirectionLabel", OBJPROP_COLOR, textColor);

      // Update strength label
      ObjectSetString(0, "StrengthLabel", OBJPROP_TEXT,
                      StringFormat("%s | Range: %.5f", strengthText, priceRange));
      ObjectSetInteger(0, "StrengthLabel", OBJPROP_COLOR, textColor);

      // Update price label
      double spread = 0;
      if (tickCounter > 0)
      {
         int lastIndex = MathMin(tickCounter, TickWindow) - 1;
         if (lastIndex >= 0)
         {
            spread = (lastTicks[lastIndex].ask - lastTicks[lastIndex].bid) * 10000;
         }
      }
      ObjectSetString(0, "PriceLabel", OBJPROP_TEXT,
                      StringFormat("Last Bid: %.5f | Spread: %.1f",
                                   lastBidPrice, spread));
   }
}

//+------------------------------------------------------------------+
//| Function to get current direction                                |
//+------------------------------------------------------------------+
int GetCurrentDirection()
{
   return currentDirection;
}

//+------------------------------------------------------------------+
//| Function to get direction strength                               |
//+------------------------------------------------------------------+
double GetDirectionStrength()
{
   return directionStrength;
}

//+------------------------------------------------------------------+
//| Function to check if market is trending up                       |
//+------------------------------------------------------------------+
bool IsBullish()
{
   return (currentDirection == DIRECTION_BULLISH && directionStrength > 0.5);
}

//+------------------------------------------------------------------+
//| Function to check if market is trending down                     |
//+------------------------------------------------------------------+
bool IsBearish()
{
   return (currentDirection == DIRECTION_BEARISH && directionStrength > 0.5);
}

//+------------------------------------------------------------------+
//| Function to check if market is in chop                           |
//+------------------------------------------------------------------+
bool IsSideways()
{
   return (currentDirection == DIRECTION_SIDEWAYS || directionStrength < 0.3);
}

//+------------------------------------------------------------------+
//| Function to get last tick data                                   |
//+------------------------------------------------------------------+
MqlTick GetLastTick()
{
   if (tickCounter > 0)
   {
      int index = MathMin(tickCounter, TickWindow) - 1;
      return lastTicks[index];
   }

   MqlTick emptyTick;
   ZeroMemory(emptyTick);
   return emptyTick;
}
