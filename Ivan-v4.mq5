//+------------------------------------------------------------------+
//|                                            MomentumGradingEA.mq5 |
//|                              Copyright 2024, MomentumGrade Corp. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2024, MomentumGrade Corp."
#property link "https://www.mql5.com"
#property version "1.10"
#property description "Momentum Grading Expert Advisor with Tick Analysis"
#property description "Grades momentum from A (strongest) to F (weakest)"

#include <Trade\Trade.mqh>
CTrade trade;

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== Momentum Parameters ===";
input int LookbackTicks = 200;        // Number of ticks to analyze
input double StrongThreshold = 0.003; // 0.3% for strong momentum
input double WeakThreshold = 0.001;   // 0.1% for weak momentum
input bool UseVolumeWeighting = true; // Use volume in calculations

input group "=== Trading Parameters ===";
input double LotSize = 0.01;         // Fixed lot size
input int TakeProfitPips = 50;       // Take profit in pips
input int StopLossPips = 30;         // Stop loss in pips
input int MaxTradesPerDay = 5;       // Maximum trades per day
input double MinGradeForTrade = 3.0; // Minimum grade to trade (A=5, F=0)
input bool EnableTrading = true;     // Enable/Disable trading

input group "=== Display Parameters ===";
input bool ShowGradeOnChart = true; // Display grade on chart
input color ColorA = clrLime;       // Grade A color
input color ColorB = clrGreen;      // Grade B color
input color ColorC = clrYellow;     // Grade C color
input color ColorD = clrOrange;     // Grade D color
input color ColorF = clrRed;        // Grade F color

//+------------------------------------------------------------------+
//| Struct Definition                                                |
//+------------------------------------------------------------------+
struct TickData
{
   double price;
   long volume;
   datetime time;

   // Constructor for easy initialization
   TickData() : price(0.0), volume(0), time(0)
   {
   }
};

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
TickData tickBuffer[]; // Circular buffer for ticks
int tickIndex = 0;
int totalTicks = 0;
double lastGrade = 0;
string lastGradeLetter = "F";
int tradesToday = 0;
datetime lastTradeDay = 0;
double gradesHistory[100]; // Store last 100 grades
int gradeIndex = 0;
bool initialized = false;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Initialize tick buffer
   int bufferSize = LookbackTicks * 2; // Double buffer for safety
   if (ArrayResize(tickBuffer, bufferSize) < 0)
   {
      Print("Error: Failed to resize tick buffer!");
      return INIT_FAILED;
   }

   // Initialize buffer elements
   for (int i = 0; i < bufferSize; i++)
   {
      tickBuffer[i].price = 0.0;
      tickBuffer[i].volume = 0;
      tickBuffer[i].time = 0;
   }

   // Initialize grades history
   ArrayInitialize(gradesHistory, 0.0);

   // Reset daily trade counter
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   lastTradeDay = StructToTime(dt);
   tradesToday = 0;

   // Set magic number
   trade.SetExpertMagicNumber(123456);
   trade.SetDeviationInPoints(10);
   trade.SetTypeFilling(ORDER_FILLING_FOK);

   // Create chart objects for display
   if (ShowGradeOnChart)
   {
      CreateChartObjects();
   }

   initialized = true;
   PrintFormat("Momentum Grading EA v%s initialized. Lookback: %d ticks, Buffer: %d",
               Version(), LookbackTicks, bufferSize);
   Print("Trading enabled: ", EnableTrading ? "YES" : "NO");

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   // Clean up chart objects
   if (ShowGradeOnChart)
   {
      DeleteChartObjects();
   }

   Print("Momentum Grading EA deinitialized. Reason: ", GetDeinitReasonText(reason));
}

//+------------------------------------------------------------------+
//| Get deinitialization reason text                                 |
//+------------------------------------------------------------------+
string GetDeinitReasonText(int reason)
{
   switch (reason)
   {
   case REASON_ACCOUNT:
      return "Account changed";
   case REASON_CHARTCHANGE:
      return "Chart changed";
   case REASON_CHARTCLOSE:
      return "Chart closed";
   case REASON_PARAMETERS:
      return "Parameters changed";
   case REASON_RECOMPILE:
      return "Program recompiled";
   case REASON_REMOVE:
      return "Program removed";
   case REASON_TEMPLATE:
      return "Template changed";
   default:
      return "Unknown reason";
   }
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Update tick data
   if (!UpdateTickData())
      return;

   // Only calculate if we have enough data
   if (totalTicks >= LookbackTicks)
   {
      // Calculate momentum grade
      double grade = CalculateMomentumGrade();
      string gradeLetter = GradeToLetter(grade);

      // Store for later use
      lastGrade = grade;
      lastGradeLetter = gradeLetter;

      // Update display
      if (ShowGradeOnChart)
      {
         UpdateChartDisplay(grade, gradeLetter);
      }

      // Check for trading signal
      if (EnableTrading)
         CheckTradingSignal(grade, gradeLetter);

      // Update history
      UpdateGradeHistory(grade);
   }
   else
   {
      // Not enough ticks yet
      if (ShowGradeOnChart)
      {
         ObjectSetString(0, "GradeLabel", OBJPROP_TEXT,
                         StringFormat("Collecting: %d/%d", totalTicks, LookbackTicks));
      }
   }
}

//+------------------------------------------------------------------+
//| Update tick data buffer                                          |
//+------------------------------------------------------------------+
bool UpdateTickData()
{
   MqlTick lastTick;
   if (!SymbolInfoTick(_Symbol, lastTick))
   {
      Print("Error: Failed to get tick data!");
      return false;
   }

   // Check if this is a new tick (not just a refresh)
   static datetime lastTickTime = 0;
   static double lastTickPrice = 0;

   if (lastTick.time == lastTickTime && lastTick.last == lastTickPrice)
      return true; // Same tick, no update needed

   // Add new tick to buffer
   tickBuffer[tickIndex].price = (lastTick.ask + lastTick.bid) / 2.0;      // Use midpoint price for momentum calculation
   tickBuffer[tickIndex].volume = lastTick.ask - lastTick.bid > 0 ? 1 : 0; // Simple volume proxy: 1 for uptick, 0 for downtick
   tickBuffer[tickIndex].time = lastTick.time;

   // Update indices
   tickIndex++;
   if (tickIndex >= ArraySize(tickBuffer))
      tickIndex = 0;

   if (totalTicks < ArraySize(tickBuffer))
      totalTicks++;

   // Store for duplicate check
   lastTickTime = lastTick.time;
   lastTickPrice = lastTick.last;

   return true;
}

//+------------------------------------------------------------------+
//| Calculate comprehensive momentum grade (0-5 scale)               |
//+------------------------------------------------------------------+
double CalculateMomentumGrade()
{
   if (totalTicks < LookbackTicks)
      return 0;

   double scores[5] = {0, 0, 0, 0, 0}; // Store scores for 5 metrics

   // 1. Price Momentum (40% weight)
   scores[0] = CalculatePriceMomentum() * 0.4;

   // 2. Tick Direction Momentum (20% weight)
   scores[1] = CalculateTickDirectionMomentum() * 0.2;

   // 3. Volume-Weighted Momentum (20% weight)
   if (UseVolumeWeighting)
      scores[2] = CalculateVolumeWeightedMomentum() * 0.2;
   else
      scores[2] = 0.1; // Baseline if not used

   // 4. Acceleration (10% weight)
   scores[3] = CalculateMomentumAcceleration() * 0.1;

   // 5. Consistency (10% weight)
   scores[4] = CalculateMomentumConsistency() * 0.1;

   // Calculate weighted sum
   double totalScore = 0;
   for (int i = 0; i < 5; i++)
      totalScore += scores[i];

   // Normalize to 0-5 scale
   totalScore = MathMin(5, MathMax(0, (totalScore + 1) * 2.5)); // Convert from -1..+1 to 0..5

   // Round to 2 decimal places
   totalScore = NormalizeDouble(totalScore, 2);
   Comment("DEBUG: PriceMom=", scores[0] / 0.4, ", TickDir=", scores[1] / 0.2, ", VolWgt=", scores[2] / 0.2, ", Accel=", scores[3] / 0.1, ", Consist=", scores[4] / 0.1, " => Grade=", totalScore);

   return totalScore;
}

//+------------------------------------------------------------------+
//| 1. Calculate Price Momentum                                      |
//+------------------------------------------------------------------+
double CalculatePriceMomentum()
{
   int startIdx = GetBufferIndex(totalTicks - LookbackTicks);
   int endIdx = GetBufferIndex(totalTicks - 1);

   if (startIdx < 0 || endIdx < 0)
      return 0;

   double startPrice = tickBuffer[startIdx].price;
   double endPrice = tickBuffer[endIdx].price;

   if (startPrice <= 0 || endPrice <= 0)
      return 0;

   // Calculate percentage change
   double momentum = (endPrice - startPrice) / startPrice;

   // Normalize to -1 to +1 scale using sigmoid-like function
   momentum = 2.0 / (1.0 + MathExp(-momentum * 100)) - 1.0;

   return momentum;
}

//+------------------------------------------------------------------+
//| 2. Calculate Tick Direction Momentum                             |
//+------------------------------------------------------------------+
double CalculateTickDirectionMomentum()
{
   int upticks = 0;
   int downticks = 0;
   int totalChecked = 0;

   for (int i = 1; i <= LookbackTicks && i < totalTicks; i++)
   {
      int idx1 = GetBufferIndex(totalTicks - i);
      int idx2 = GetBufferIndex(totalTicks - i - 1);

      if (idx1 < 0 || idx2 < 0)
         continue;

      if (tickBuffer[idx1].price > tickBuffer[idx2].price)
         upticks++;
      else if (tickBuffer[idx1].price < tickBuffer[idx2].price)
         downticks++;

      totalChecked++;
   }

   if (totalChecked == 0)
      return 0;

   return (double)(upticks - downticks) / totalChecked;
}

//+------------------------------------------------------------------+
//| 3. Calculate Volume-Weighted Momentum                            |
//+------------------------------------------------------------------+
double CalculateVolumeWeightedMomentum()
{
   if (totalTicks < 2)
      return 0;

   double totalVolume = 0;
   double volumeWeightedChange = 0;

   for (int i = 1; i <= LookbackTicks && i < totalTicks; i++)
   {
      int idx1 = GetBufferIndex(totalTicks - i);
      int idx2 = GetBufferIndex(totalTicks - i - 1);

      if (idx1 < 0 || idx2 < 0)
         continue;

      double priceChange = tickBuffer[idx1].price - tickBuffer[idx2].price;
      long tickVolume = MathMax(1, tickBuffer[idx1].volume); // Avoid zero volume

      volumeWeightedChange += priceChange * tickVolume;
      totalVolume += tickVolume;
   }

   if (totalVolume <= 0)
      return 0;

   double avgPriceChange = volumeWeightedChange / totalVolume;

   // Normalize using average price
   int recentIdx = GetBufferIndex(totalTicks - 1);
   if (recentIdx < 0)
      return 0;

   double recentPrice = tickBuffer[recentIdx].price;
   if (recentPrice <= 0)
      return 0;

   double normalized = avgPriceChange / recentPrice;

   // Bound to -1..+1
   return MathMax(-1.0, MathMin(1.0, normalized * 100));
}

//+------------------------------------------------------------------+
//| 4. Calculate Momentum Acceleration                               |
//+------------------------------------------------------------------+
double CalculateMomentumAcceleration()
{
   if (LookbackTicks < 20 || totalTicks < LookbackTicks)
      return 0;

   int quarter = MathMax(5, LookbackTicks / 4);

   // Calculate momentum in first half
   double firstHalfMomentum = 0;
   int firstHalfCount = 0;

   for (int i = LookbackTicks - 1; i >= LookbackTicks / 2; i--)
   {
      int idx1 = GetBufferIndex(totalTicks - i);
      int idx2 = GetBufferIndex(totalTicks - i - 1);

      if (idx1 >= 0 && idx2 >= 0)
      {
         double change = tickBuffer[idx1].price - tickBuffer[idx2].price;
         firstHalfMomentum += change;
         firstHalfCount++;
      }
   }

   // Calculate momentum in second half
   double secondHalfMomentum = 0;
   int secondHalfCount = 0;

   for (int i = (LookbackTicks / 2) - 1; i >= 0; i--)
   {
      int idx1 = GetBufferIndex(totalTicks - i);
      int idx2 = GetBufferIndex(totalTicks - i - 1);

      if (idx1 >= 0 && idx2 >= 0)
      {
         double change = tickBuffer[idx1].price - tickBuffer[idx2].price;
         secondHalfMomentum += change;
         secondHalfCount++;
      }
   }

   if (firstHalfCount == 0 || secondHalfCount == 0)
      return 0;

   firstHalfMomentum /= firstHalfCount;
   secondHalfMomentum /= secondHalfCount;

   // Acceleration = second half - first half
   double acceleration = secondHalfMomentum - firstHalfMomentum;

   // Normalize
   int recentIdx = GetBufferIndex(totalTicks - 1);
   if (recentIdx < 0 || tickBuffer[recentIdx].price == 0)
      return 0;

   double normalized = acceleration / tickBuffer[recentIdx].price;

   // Bound to -1..+1
   return MathMax(-1.0, MathMin(1.0, normalized * 1000));
}

//+------------------------------------------------------------------+
//| 5. Calculate Momentum Consistency                                |
//+------------------------------------------------------------------+
double CalculateMomentumConsistency()
{
   if (totalTicks < 10)
      return 0; // Neutral if not enough data

   // Check if momentum has been consistently in one direction
   int positivePeriods = 0;
   int totalPeriods = 0;

   // Check multiple shorter periods
   int periodLength = MathMax(5, LookbackTicks / 10);

   for (int start = 0; start < LookbackTicks - periodLength; start += periodLength / 2)
   {
      int startIdx = GetBufferIndex(totalTicks - start - periodLength);
      int endIdx = GetBufferIndex(totalTicks - start - 1);

      if (startIdx >= 0 && endIdx >= 0 && tickBuffer[startIdx].price > 0)
      {
         double periodMomentum = (tickBuffer[endIdx].price - tickBuffer[startIdx].price) / tickBuffer[startIdx].price;
         if (periodMomentum > 0.0001) // Small threshold to avoid noise
            positivePeriods++;
         else if (periodMomentum < -0.0001)
            positivePeriods--; // Count negative as opposite

         totalPeriods++;
      }
   }

   if (totalPeriods == 0)
      return 0;

   // Returns ratio from -1 (all negative) to +1 (all positive)
   return (double)positivePeriods / totalPeriods;
}

//+------------------------------------------------------------------+
//| Convert numeric grade to letter grade                            |
//+------------------------------------------------------------------+
string GradeToLetter(double grade)
{
   if (grade >= 4.5)
      return "A+";
   if (grade >= 4.0)
      return "A";
   if (grade >= 3.5)
      return "A-";
   if (grade >= 3.0)
      return "B+";
   if (grade >= 2.5)
      return "B";
   if (grade >= 2.0)
      return "B-";
   if (grade >= 1.5)
      return "C+";
   if (grade >= 1.0)
      return "C";
   if (grade >= 0.5)
      return "D";
   return "F";
}

//+------------------------------------------------------------------+
//| Get color for grade display                                      |
//+------------------------------------------------------------------+
color GetGradeColor(string gradeLetter)
{
   if (StringFind(gradeLetter, "A+") >= 0 || StringFind(gradeLetter, "A") >= 0)
      return ColorA;
   if (StringFind(gradeLetter, "B+") >= 0 || StringFind(gradeLetter, "B") >= 0)
      return ColorB;
   if (StringFind(gradeLetter, "C+") >= 0 || StringFind(gradeLetter, "C") >= 0)
      return ColorC;
   if (StringFind(gradeLetter, "D") >= 0)
      return ColorD;
   return ColorF;
}

//+------------------------------------------------------------------+
//| Check for trading signals                                        |
//+------------------------------------------------------------------+
void CheckTradingSignal(double grade, string gradeLetter)
{
   // Check if we're allowed to trade
   if (!EnableTrading || !MQLInfoInteger(MQL_TRADE_ALLOWED))
      return;

   // Check daily trade limit
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   datetime today = StructToTime(dt);

   /*if (today != lastTradeDay)
   {
      tradesToday = 0;
      lastTradeDay = today;
      Print("New trading day started: ", TimeToString(today));
   }*/

   if (tradesToday >= MaxTradesPerDay)
   {
      if (ShowGradeOnChart)
         ObjectSetString(0, "TradeStatus", OBJPROP_TEXT, "Daily Limit Reached");
      return;
   }

   // Check if we have open positions
   if (PositionsTotal() > 0)
   {
      // Trailing stop management
      double trailingStopPips = 1; // Trailing stop in pips (customize as needed)
      double trailingStop = trailingStopPips * 10 * SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      for (int i = 0; i < PositionsTotal(); i++)
      {
         ulong ticket = PositionGetTicket(i);
         if (PositionSelectByTicket(ticket))
         {
            string symbol = PositionGetString(POSITION_SYMBOL);
            if (symbol != _Symbol)
               continue;
            double openPrice = PositionGetDouble(POSITION_PRICE_OPEN);
            double sl = PositionGetDouble(POSITION_SL);
            double volume = PositionGetDouble(POSITION_VOLUME);
            long type = PositionGetInteger(POSITION_TYPE);
            double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
            double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
            double newSL = 0;
            // For BUY positions
            if (type == POSITION_TYPE_BUY)
            {
               double profitPips = (bid - openPrice) / SymbolInfoDouble(_Symbol, SYMBOL_POINT) / 10;
               if (profitPips > trailingStopPips)
               {
                  newSL = bid - trailingStop;
                  if (sl < newSL || sl == 0)
                  {
                     trade.PositionModify(ticket, NormalizeDouble(newSL, _Digits), PositionGetDouble(POSITION_TP));
                  }
               }
            }
            // For SELL positions
            else if (type == POSITION_TYPE_SELL)
            {
               double profitPips = (openPrice - ask) / SymbolInfoDouble(_Symbol, SYMBOL_POINT) / 10;
               if (profitPips > trailingStopPips)
               {
                  newSL = ask + trailingStop;
                  if (sl == 0 || sl > newSL)
                  {
                     trade.PositionModify(ticket, NormalizeDouble(newSL, _Digits), PositionGetDouble(POSITION_TP));
                  }
               }
            }
         }
      }
      return;
   }

   // Check minimum grade requirement
   // Comment("Grade:", DoubleToString(grade));
   if (grade < MinGradeForTrade)
   {
      if (ShowGradeOnChart && ObjectFind(0, "TradeStatus") >= 0)
         ObjectSetString(0, "TradeStatus", OBJPROP_TEXT,
                         StringFormat("Grade too low: %s", gradeLetter));
      return;
   }

   // Get current price
   MqlTick currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Error: Failed to get current tick for trading");
      return;
   }

   // Calculate TP/SL levels
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double ask = currentTick.ask;
   double bid = currentTick.bid;
   double spread = (ask - bid) / point;

   // Adjust for spread if necessary
   double tpPoints = TakeProfitPips * 10 * point;
   double slPoints = StopLossPips * 10 * point;

   // Minimum TP should be greater than spread
   if (tpPoints <= spread * point)
      tpPoints = spread * point * 2;

   // Trading logic based on grade
   bool tradeExecuted = false;
   string comment = StringFormat("Grade %s (%.2f)", gradeLetter, grade);

   if (grade >= 3.005) // A grade - strong positive momentum
   {
      // Strong buy signal
      double buySL = NormalizeDouble(bid - slPoints, _Digits);
      double buyTP = NormalizeDouble(bid + tpPoints, _Digits);

      if (buySL > 0 && buyTP > 0 && buyTP > bid)
      {
         tradeExecuted = trade.Buy(LotSize, _Symbol, bid, buySL, buyTP, comment);
         if (tradeExecuted)
         {
            tradesToday++;
            PrintFormat("Opened BUY position. Grade: %s (%.2f), Lots: %.2f, SL: %.5f, TP: %.5f",
                        gradeLetter, grade, LotSize, buySL, buyTP);
         }
      }
   }
   else if (grade < 3.005 && grade >= 3 && grade > 0) // D/F grade - strong negative momentum
   {
      // Strong sell signal
      double sellSL = NormalizeDouble(ask + slPoints, _Digits);
      double sellTP = NormalizeDouble(ask - tpPoints, _Digits);

      if (sellSL > 0 && sellTP > 0 && sellTP < ask)
      {
         // tradeExecuted = trade.Sell(LotSize, _Symbol, ask, sellSL, sellTP, comment);
         if (tradeExecuted)
         {
            tradesToday++;
            PrintFormat("Opened SELL position. Grade: %s (%.2f), Lots: %.2f, SL: %.5f, TP: %.5f",
                        gradeLetter, grade, LotSize, sellSL, sellTP);
         }
      }
   }

   if (tradeExecuted && ShowGradeOnChart)
   {
      ObjectSetString(0, "TradeStatus", OBJPROP_TEXT,
                      StringFormat("Trade %s opened", gradeLetter));
   }
}

//+------------------------------------------------------------------+
//| Helper function to get circular buffer index                     |
//+------------------------------------------------------------------+
int GetBufferIndex(int tickNumber)
{
   if (tickNumber < 0 || tickNumber >= totalTicks)
      return -1;

   // Calculate the actual index in the circular buffer
   int bufferSize = ArraySize(tickBuffer);
   int idx = (tickIndex - totalTicks + tickNumber) % bufferSize;

   if (idx < 0)
      idx += bufferSize;

   return idx;
}

//+------------------------------------------------------------------+
//| Update grade history array                                       |
//+------------------------------------------------------------------+
void UpdateGradeHistory(double grade)
{
   gradesHistory[gradeIndex] = grade;
   gradeIndex = (gradeIndex + 1) % ArraySize(gradesHistory);
}

//+------------------------------------------------------------------+
//| Calculate average grade                                          |
//+------------------------------------------------------------------+
double GetAverageGrade()
{
   double sum = 0;
   int count = 0;

   for (int i = 0; i < ArraySize(gradesHistory); i++)
   {
      if (gradesHistory[i] > 0)
      {
         sum += gradesHistory[i];
         count++;
      }
   }

   return count > 0 ? sum / count : 0;
}

//+------------------------------------------------------------------+
//| Create chart display objects                                     |
//+------------------------------------------------------------------+
void CreateChartObjects()
{
   // Grade label
   ObjectCreate(0, "GradeLabel", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_XDISTANCE, 50);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_YDISTANCE, 20);
   ObjectSetString(0, "GradeLabel", OBJPROP_TEXT, "Grade: F");
   ObjectSetInteger(0, "GradeLabel", OBJPROP_FONTSIZE, 20);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_COLOR, ColorF);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_BACK, false);

   // Momentum value
   ObjectCreate(0, "MomentumValue", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "MomentumValue", OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, "MomentumValue", OBJPROP_XDISTANCE, 50);
   ObjectSetInteger(0, "MomentumValue", OBJPROP_YDISTANCE, 45);
   ObjectSetString(0, "MomentumValue", OBJPROP_TEXT, "0.00");
   ObjectSetInteger(0, "MomentumValue", OBJPROP_FONTSIZE, 12);
   ObjectSetInteger(0, "MomentumValue", OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, "MomentumValue", OBJPROP_BACK, false);

   // Average grade
   ObjectCreate(0, "AvgGrade", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "AvgGrade", OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, "AvgGrade", OBJPROP_XDISTANCE, 50);
   ObjectSetInteger(0, "AvgGrade", OBJPROP_YDISTANCE, 65);
   ObjectSetString(0, "AvgGrade", OBJPROP_TEXT, "Avg: 0.00");
   ObjectSetInteger(0, "AvgGrade", OBJPROP_FONTSIZE, 10);
   ObjectSetInteger(0, "AvgGrade", OBJPROP_COLOR, clrSilver);
   ObjectSetInteger(0, "AvgGrade", OBJPROP_BACK, false);

   // Trade status
   ObjectCreate(0, "TradeStatus", OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "TradeStatus", OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, "TradeStatus", OBJPROP_XDISTANCE, 50);
   ObjectSetInteger(0, "TradeStatus", OBJPROP_YDISTANCE, 85);
   ObjectSetString(0, "TradeStatus", OBJPROP_TEXT, "Ready");
   ObjectSetInteger(0, "TradeStatus", OBJPROP_FONTSIZE, 10);
   ObjectSetInteger(0, "TradeStatus", OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, "TradeStatus", OBJPROP_BACK, false);

   // Info panel background
   ObjectCreate(0, "InfoPanel", OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_CORNER, CORNER_RIGHT_UPPER);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_XDISTANCE, 50);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_YDISTANCE, 10);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_XSIZE, 50);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_YSIZE, 90);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_BGCOLOR, clrBlack);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_BORDER_COLOR, clrGray);
   ObjectSetInteger(0, "InfoPanel", OBJPROP_BACK, true);
}

//+------------------------------------------------------------------+
//| Update chart display                                             |
//+------------------------------------------------------------------+
void UpdateChartDisplay(double grade, string gradeLetter)
{
   if (!ShowGradeOnChart || !ObjectFind(0, "GradeLabel"))
      return;

   // Update grade label
   ObjectSetString(0, "GradeLabel", OBJPROP_TEXT, "Grade: " + gradeLetter);
   ObjectSetInteger(0, "GradeLabel", OBJPROP_COLOR, GetGradeColor(gradeLetter));

   // Update momentum value
   ObjectSetString(0, "MomentumValue", OBJPROP_TEXT, StringFormat("%.2f", grade));

   // Update average grade
   double avgGrade = GetAverageGrade();
   string avgLetter = GradeToLetter(avgGrade);
   ObjectSetString(0, "AvgGrade", OBJPROP_TEXT,
                   StringFormat("Avg: %.2f (%s)", avgGrade, avgLetter));

   // Update trade status
   string status = StringFormat("Trades: %d/%d", tradesToday, MaxTradesPerDay);
   ObjectSetString(0, "TradeStatus", OBJPROP_TEXT, status);
}

//+------------------------------------------------------------------+
//| Delete chart objects                                             |
//+------------------------------------------------------------------+
void DeleteChartObjects()
{
   string objects[] = {"GradeLabel", "MomentumValue", "AvgGrade", "TradeStatus", "InfoPanel"};

   for (int i = 0; i < ArraySize(objects); i++)
   {
      if (ObjectFind(0, objects[i]) >= 0)
         ObjectDelete(0, objects[i]);
   }
}

//+------------------------------------------------------------------+
//| Get version string                                               |
//+------------------------------------------------------------------+
string Version()
{
   return "1.10";
}

//+------------------------------------------------------------------+
//| Trade Transaction function                                       |
//+------------------------------------------------------------------+
void OnTradeTransaction(const MqlTradeTransaction &trans,
                        const MqlTradeRequest &request,
                        const MqlTradeResult &result)
{
   // Log trade transactions
   if (trans.type == TRADE_TRANSACTION_DEAL_ADD)
   {
      if (HistoryDealSelect(trans.deal))
      {
         long dealType = HistoryDealGetInteger(trans.deal, DEAL_TYPE);
         if (dealType == DEAL_TYPE_BUY || dealType == DEAL_TYPE_SELL)
         {
            double profit = HistoryDealGetDouble(trans.deal, DEAL_PROFIT);
            double commission = HistoryDealGetDouble(trans.deal, DEAL_COMMISSION);
            double swap = HistoryDealGetDouble(trans.deal, DEAL_SWAP);
            double volume = HistoryDealGetDouble(trans.deal, DEAL_VOLUME);
            string symbol = HistoryDealGetString(trans.deal, DEAL_SYMBOL);

            PrintFormat("Trade closed: %s %s %.2f lots, P&L: %.2f (Comm: %.2f, Swap: %.2f)",
                        symbol,
                        dealType == DEAL_TYPE_BUY ? "BUY" : "SELL",
                        volume,
                        profit,
                        commission,
                        swap);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Timer function for periodic updates                              |
//+------------------------------------------------------------------+
void OnTimer()
{
   // Could be used for periodic logging or cleanup
}
//+------------------------------------------------------------------+