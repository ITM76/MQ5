#include <Arrays/ArrayDouble.mqh>
#include <Trade/Trade.mqh>

CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;
CHistoryOrderInfo histInfo;
CDealInfo dealInfo;

// Input parameters
input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input double InpCommission = 1.4;

input group "Moving Average Settings";
input int MAPeriod = 8;                   // Moving Average Period
input ENUM_MA_METHOD MAMethod = MODE_SMA; // Moving Average Method
input int AnglePeriod = 5;                // Period for angle calculation
input bool ShowAlerts = true;             // Show alert messages

input group "Fast Market Detection";
static input int VolatilityPeriod = 14;
static input double VolatilityThreshold = 2.0;
static input int PriceMovementPeriod = 5;
static input double FastMovePipsThreshold = 50;
static input bool EnableFastMarketProtection = true;

input group "Trading Strategy Settings";
input double MinAngleForTrade = 15.0;
input double StrongTrendAngle = 35.0;
input int MaxPositions = 3;
input double RiskPercent = 2.0;
input bool UseDynamicLotSize = true;
input double StopLossPips = 30.0;
input double TakeProfitPips = 60.0;
input bool UseTrailingStop = true;
input double TrailingStopPips = 20.0;
input double TrailingStepPips = 5.0;

input group "Advanced Analysis";
input bool UseMultiTimeframe = true;
input ENUM_TIMEFRAMES HigherTF = PERIOD_H1;
input bool UseSupportResistance = true;
input int S_R_Lookback = 100;
input double S_R_Strength = 2.0;

input group "Profit Optimization Logging";
input bool EnableProfitLogging = true;
input bool LogToFile = true;
input int LogFrequency = 100;
input bool LogTradeDecisions = true;
input bool LogMarketConditions = true;

// Global variables
double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
int numberOfBuyPositions = 0;
int numberOfSellPositions = 0;
int currentSpreadPoints = 0;

// Position price tracking
double buyPositionPrice = 0;
double sellPositionPrice = 0;
double buyStopPositionPrice = 0;
double sellStopPositionPrice = 0;
double buyLastPositionPrice = 0;
double sellLastPositionPrice = 0;

// Recovery and profit tracking
double recoveryProfit = DBL_MIN;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfitMin = 10000;
double currentSellProfitMin = 10000;
double buyProfit = 0;
double sellProfit = 0;
double recoveryProfitPoint = 0;

// Order tracking
int pendingBuyOrders = 0;
int pendingSellOrders = 0;

double tradingLots = 0;
MqlTick currentTick, previousTick;

// Fast market detection variables
bool isFastMarket = false;
double currentVolatility = 0;
double priceMovementSpeed = 0;
double spreadWideningRatio = 1.0;
datetime lastFastMarketAlert = 0;

// Enhanced trading variables
double optimalLotSize = 0;
double accountBalance = 0;
double accountEquity = 0;
double riskPerTrade = 0;
double atrValue = 0;

// Multi-timeframe analysis
double maHigherTF = 0;
double angleHigherTF = 0;

// Support Resistance
double supportLevels[5];
double resistanceLevels[5];
double currentSupport = 0;
double currentResistance = 0;

// Market structure
bool isUptrend = false;
bool isDowntrend = false;
bool isRanging = false;
double marketMomentum = 0;

// Trading session
bool isLondonSession = false;
bool isNewYorkSession = false;
bool isAsianSession = false;

// Risk management
double maxDailyLoss = 0;
double dailyLoss = 0;
datetime lastDailyReset = 0;
int consecutiveLosses = 0;
int consecutiveWins = 0;

// Advanced angle analysis
double angleMA[5];
int angleIndex = 0;
double angleSlope = 0;
double angleAcceleration = 0;

// Price action
double bodySizes[10];
double bodySizeAvg = 0;
bool hasBigCandle = false;

// Profit logging variables
string logFileName;
int tickCounter = 0;
double totalCommissionPaid = 0;
double totalProfit = 0;
double totalLoss = 0;
int winningTrades = 0;
int losingTrades = 0;
double maxProfit = 0;
double maxDrawdown = 0;
double equityPeak = 0;
datetime lastTradeTime = 0;
MqlDateTime lastLogDate;
int fastMarketAvoidanceCount = 0;
datetime lastAvoidanceLog = 0;

// Trade analysis arrays
double tradeProfits[];
datetime tradeTimes[];
string tradeReasons[];

// Indicator handles
int maHandle;
double maBuffer[];
double angleBuffer[];
int atrHandle;
int maHigherHandle;
int maSlowHandle;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   // Create indicator handles
   maHandle = iMA(_Symbol, _Period, MAPeriod, 0, MAMethod, PRICE_CLOSE);
   atrHandle = iATR(_Symbol, _Period, 14);
   maSlowHandle = iMA(_Symbol, _Period, 21, 0, MODE_SMA, PRICE_CLOSE);

   if (UseMultiTimeframe)
   {
      maHigherHandle = iMA(_Symbol, HigherTF, MAPeriod, 0, MAMethod, PRICE_CLOSE);
   }

   if (maHandle == INVALID_HANDLE || atrHandle == INVALID_HANDLE)
   {
      Print("Failed to create indicator handles!");
      return (INIT_FAILED);
   }

   trade.SetExpertMagicNumber(InpMagicnumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   ArraySetAsSeries(maBuffer, true);
   ArraySetAsSeries(angleBuffer, true);

   // Initialize arrays
   ArrayInitialize(supportLevels, 0);
   ArrayInitialize(resistanceLevels, 0);
   ArrayInitialize(angleMA, 0);

   // Calculate initial values
   accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   accountEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   maxDailyLoss = accountBalance * 0.02;
   lastDailyReset = iTime(_Symbol, PERIOD_D1, 0);

   InitializeLogging();
   Print("Advanced Trading System initialized successfully");
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   GenerateFinalReport();
   if (atrHandle != INVALID_HANDLE)
      IndicatorRelease(atrHandle);
   if (maHandle != INVALID_HANDLE)
      IndicatorRelease(maHandle);
   if (maHigherHandle != INVALID_HANDLE)
      IndicatorRelease(maHigherHandle);
   if (maSlowHandle != INVALID_HANDLE)
      IndicatorRelease(maSlowHandle);
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   // Update account information
   accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
   accountEquity = AccountInfoDouble(ACCOUNT_EQUITY);

   // Check daily reset
   CheckDailyReset();

   // Update trading session
   UpdateTradingSession();

   // Get current tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
      return;

   // Fast market detection
   if (EnableFastMarketProtection)
   {
      CheckFastMarketConditions();
   }

   // Get indicator values
   if (CopyBuffer(maHandle, 0, 0, AnglePeriod + 10, maBuffer) < AnglePeriod + 10)
      return;

   double atrBuffer[1];
   if (CopyBuffer(atrHandle, 0, 0, 1, atrBuffer) < 1)
      return;
   atrValue = atrBuffer[0];

   // Multi-timeframe analysis
   if (UseMultiTimeframe)
   {
      UpdateMultiTimeframeAnalysis();
   }

   // Support Resistance
   if (UseSupportResistance)
   {
      UpdateSupportResistance();
   }

   // Market structure analysis
   AnalyzeMarketStructure();

   // Price action analysis
   AnalyzePriceAction();

   // Calculate current angle with enhanced analysis
   double currentAngle = CalculateEnhancedAngle();

   // Risk management calculations
   CalculateRiskParameters();

   // Display enhanced comments
   DisplayEnhancedComments(currentAngle);

   // Logging
   currentSpreadPoints = (int)GetPipsBetween(currentTick.ask, currentTick.bid);
   GetStatistics();

   LogTradingData("Tick_Update");
   if (LogMarketConditions)
   {
      LogMarketAnalysis();
   }
   GeneratePerformanceReport();

   // Update trailing stops
   if (UseTrailingStop)
   {
      UpdateTrailingStops();
   }

   // Trading decision
   if (!isFastMarket || !EnableFastMarketProtection)
   {
      AdvancedTradeDecision(currentAngle);
   }
}

//+------------------------------------------------------------------+
//| Initialize logging system                                       |
//+------------------------------------------------------------------+
void InitializeLogging()
{
   if (LogToFile)
   {
      logFileName = "MA_Angle_Profit_Log_" + _Symbol + "_" + IntegerToString(TimeCurrent()) + ".csv";
      WriteLogHeader();
   }

   // Initialize arrays for trade analysis
   ArrayResize(tradeProfits, 0);
   ArrayResize(tradeTimes, 0);
   ArrayResize(tradeReasons, 0);

   // Get current account equity as starting point
   equityPeak = AccountInfoDouble(ACCOUNT_EQUITY);

   Print("Profit logging initialized. File: " + logFileName);
}

//+------------------------------------------------------------------+
//| Write CSV header for detailed analysis                          |
//+------------------------------------------------------------------+
void WriteLogHeader()
{
   if (!LogToFile)
      return;

   int fileHandle = FileOpen(logFileName, FILE_WRITE | FILE_CSV | FILE_COMMON);
   if (fileHandle != INVALID_HANDLE)
   {
      string header = "DateTime,Symbol,Spread,MA_Angle,Market_Condition,Position_Type,";
      header += "Entry_Price,Lot_Size,Exit_Price,Profit,Commission,Total_PnL,";
      header += "Buy_Positions,Sell_Positions,Buy_Profit,Sell_Profit,Equity,Balance,";
      header += "Fast_Market,Volatility,Price_Speed,Decision_Reason";

      FileWrite(fileHandle, header);
      FileClose(fileHandle);
   }
}

//+------------------------------------------------------------------+
//| Main logging function                                           |
//+------------------------------------------------------------------+
void LogTradingData(string reason)
{
   if (!EnableProfitLogging)
      return;

   tickCounter++;
   if (tickCounter % LogFrequency != 0 && reason != "Trade_Executed")
      return;

   string logEntry = "";

   // Basic trade information
   logEntry += TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES) + ",";
   logEntry += _Symbol + ",";
   logEntry += IntegerToString(currentSpreadPoints) + ",";
   logEntry += DoubleToString(CalculateEnhancedAngle(), 2) + ",";
   logEntry += (isFastMarket ? "Fast" : "Normal") + ",";

   // Position information
   if (numberOfBuyPositions > 0)
      logEntry += "BUY," + DoubleToString(buyPositionPrice, _Digits) + ",";
   else if (numberOfSellPositions > 0)
      logEntry += "SELL," + DoubleToString(sellPositionPrice, _Digits) + ",";
   else
      logEntry += "FLAT,0,";

   logEntry += DoubleToString(tradingLots, 2) + ",";
   logEntry += DoubleToString(currentTick.ask, _Digits) + ",";
   logEntry += DoubleToString(currentProfit, 2) + ",";
   logEntry += DoubleToString(InpCommission, 2) + ",";
   logEntry += DoubleToString(GetTotalNetProfit(), 2) + ",";

   // Portfolio information
   logEntry += IntegerToString(numberOfBuyPositions) + ",";
   logEntry += IntegerToString(numberOfSellPositions) + ",";
   logEntry += DoubleToString(currentBuyProfit, 2) + ",";
   logEntry += DoubleToString(currentSellProfit, 2) + ",";
   logEntry += DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + ",";
   logEntry += DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + ",";

   // Market conditions
   logEntry += (isFastMarket ? "Yes" : "No") + ",";
   logEntry += DoubleToString(currentVolatility / SymbolInfoDouble(_Symbol, SYMBOL_POINT), 1) + ",";
   logEntry += DoubleToString(priceMovementSpeed, 1) + ",";
   logEntry += reason;

   // Output log
   if (LogToFile)
   {
      WriteToLogFile(logEntry);
   }

   if (LogTradeDecisions && reason == "Trade_Executed")
   {
      Print("PROFIT_LOG: ", logEntry);
   }
}

//+------------------------------------------------------------------+
//| Write to log file                                               |
//+------------------------------------------------------------------+
void WriteToLogFile(string logEntry)
{
   int fileHandle = FileOpen(logFileName, FILE_WRITE | FILE_CSV | FILE_COMMON);
   if (fileHandle != INVALID_HANDLE)
   {
      FileSeek(fileHandle, 0, SEEK_END);
      FileWrite(fileHandle, logEntry);
      FileClose(fileHandle);
   }
}

//+------------------------------------------------------------------+
//| Log trade execution with detailed analysis                      |
//+------------------------------------------------------------------+
void LogTradeExecution(string tradeType, string reason, double price)
{
   if (!LogTradeDecisions)
      return;

   string logMsg = "TRADE_EXECUTED: " + tradeType +
                   " | Price: " + DoubleToString(price, _Digits) +
                   " | Lots: " + DoubleToString(tradingLots, 2) +
                   " | Reason: " + reason +
                   " | Angle: " + DoubleToString(CalculateEnhancedAngle(), 2) +
                   " | FastMarket: " + (isFastMarket ? "Yes" : "No") +
                   " | Spread: " + IntegerToString(currentSpreadPoints) +
                   " | Equity: " + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2);

   Print(logMsg);

   // Store for performance analysis
   int index = ArraySize(tradeProfits);
   ArrayResize(tradeProfits, index + 1);
   ArrayResize(tradeTimes, index + 1);
   ArrayResize(tradeReasons, index + 1);

   tradeTimes[index] = TimeCurrent();
   tradeReasons[index] = reason;
   tradeProfits[index] = 0;

   // Log to CSV
   LogTradingData("Trade_Executed_" + tradeType + "_" + reason);
}

//+------------------------------------------------------------------+
//| Log trade closure with PnL analysis                             |
//+------------------------------------------------------------------+
void LogTradeClosure(string tradeType, double profit, string reason)
{
   if (!LogTradeDecisions)
      return;

   // Update performance metrics
   if (profit > 0)
   {
      winningTrades++;
      totalProfit += profit;
   }
   else
   {
      losingTrades++;
      totalLoss += profit;
   }

   maxProfit = MathMax(maxProfit, totalProfit + totalLoss);

   double currentEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   equityPeak = MathMax(equityPeak, currentEquity);
   double currentDrawdown = equityPeak - currentEquity;
   maxDrawdown = MathMax(maxDrawdown, currentDrawdown);

   string logMsg = "TRADE_CLOSED: " + tradeType +
                   " | PnL: " + DoubleToString(profit, 2) +
                   " | Reason: " + reason +
                   " | Total PnL: " + DoubleToString(GetTotalNetProfit(), 2) +
                   " | Win Rate: " + DoubleToString(GetWinRate() * 100, 1) + "%" +
                   " | Avg Win: " + DoubleToString(GetAverageWin(), 2) +
                   " | Avg Loss: " + DoubleToString(GetAverageLoss(), 2) +
                   " | Max DD: " + DoubleToString(maxDrawdown, 2);

   Print(logMsg);

   // Update the profit for the most recent trade
   if (ArraySize(tradeProfits) > 0)
   {
      tradeProfits[ArraySize(tradeProfits) - 1] = profit;
   }
}

//+------------------------------------------------------------------+
//| Calculate performance metrics                                   |
//+------------------------------------------------------------------+
double GetTotalNetProfit()
{
   return totalProfit + totalLoss;
}

double GetWinRate()
{
   int totalTrades = winningTrades + losingTrades;
   return (totalTrades > 0) ? (double)winningTrades / totalTrades : 0;
}

double GetAverageWin()
{
   return (winningTrades > 0) ? totalProfit / winningTrades : 0;
}

double GetAverageLoss()
{
   return (losingTrades > 0) ? totalLoss / losingTrades : 0;
}

double GetProfitFactor()
{
   return (totalLoss != 0) ? MathAbs(totalProfit / totalLoss) : (totalProfit > 0 ? 100 : 0);
}

//+------------------------------------------------------------------+
//| Log market condition analysis                                   |
//+------------------------------------------------------------------+
void LogMarketAnalysis()
{
   if (!LogMarketConditions)
      return;

   string analysis = "MARKET_ANALYSIS: " +
                     "Volatility: " + DoubleToString(currentVolatility / SymbolInfoDouble(_Symbol, SYMBOL_POINT), 1) + " pips | " +
                     "Price Speed: " + DoubleToString(priceMovementSpeed, 1) + " pips/tick | " +
                     "Spread Ratio: " + DoubleToString(spreadWideningRatio, 2) + "x | " +
                     "MA Angle: " + DoubleToString(CalculateEnhancedAngle(), 2) + "° | " +
                     "Trend: " + GetAngleDescription(CalculateEnhancedAngle());

   if (LogMarketConditions)
   {
      Print(analysis);
   }
}

//+------------------------------------------------------------------+
//| Periodic performance report                                     |
//+------------------------------------------------------------------+
void GeneratePerformanceReport()
{
   MqlDateTime currentTime;
   TimeToStruct(TimeCurrent(), currentTime);

   // Generate report at the start of each hour
   if (currentTime.hour != lastLogDate.hour)
   {
      string report = "HOURLY_PERFORMANCE_REPORT:\n";
      report += "================================\n";
      report += "Total Trades: " + IntegerToString(winningTrades + losingTrades) + "\n";
      report += "Win Rate: " + DoubleToString(GetWinRate() * 100, 1) + "%\n";
      report += "Total PnL: " + DoubleToString(GetTotalNetProfit(), 2) + "\n";
      report += "Profit Factor: " + DoubleToString(GetProfitFactor(), 2) + "\n";
      report += "Average Win: " + DoubleToString(GetAverageWin(), 2) + "\n";
      report += "Average Loss: " + DoubleToString(GetAverageLoss(), 2) + "\n";
      report += "Max Drawdown: " + DoubleToString(maxDrawdown, 2) + "\n";
      report += "Current Equity: " + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + "\n";
      report += "Fast Market Trades Avoided: " + IntegerToString(fastMarketAvoidanceCount) + "\n";

      Print(report);
      lastLogDate = currentTime;
   }
}

//+------------------------------------------------------------------+
//| Final performance report on deinit                              |
//+------------------------------------------------------------------+
void GenerateFinalReport()
{
   string report = "FINAL_PERFORMANCE_REPORT:\n";
   report += "============================\n";
   report += "Session Start: " + TimeToString(TimeCurrent(), TIME_DATE | TIME_MINUTES) + "\n";
   report += "Total Trades: " + IntegerToString(winningTrades + losingTrades) + "\n";
   report += "Winning Trades: " + IntegerToString(winningTrades) + "\n";
   report += "Losing Trades: " + IntegerToString(losingTrades) + "\n";
   report += "Win Rate: " + DoubleToString(GetWinRate() * 100, 2) + "%\n";
   report += "Total Profit: " + DoubleToString(totalProfit, 2) + "\n";
   report += "Total Loss: " + DoubleToString(totalLoss, 2) + "\n";
   report += "Net PnL: " + DoubleToString(GetTotalNetProfit(), 2) + "\n";
   report += "Profit Factor: " + DoubleToString(GetProfitFactor(), 2) + "\n";
   report += "Average Win: " + DoubleToString(GetAverageWin(), 2) + "\n";
   report += "Average Loss: " + DoubleToString(GetAverageLoss(), 2) + "\n";
   report += "Max Drawdown: " + DoubleToString(maxDrawdown, 2) + "\n";
   report += "Fast Market Avoidances: " + IntegerToString(fastMarketAvoidanceCount) + "\n";
   report += "Final Equity: " + DoubleToString(AccountInfoDouble(ACCOUNT_EQUITY), 2) + "\n";
   report += "Final Balance: " + DoubleToString(AccountInfoDouble(ACCOUNT_BALANCE), 2) + "\n";

   Print(report);

   // Save final report to file
   if (LogToFile)
   {
      int fileHandle = FileOpen("Final_Report_" + _Symbol + "_" + IntegerToString(TimeCurrent()) + ".txt", FILE_WRITE | FILE_TXT | FILE_COMMON);
      if (fileHandle != INVALID_HANDLE)
      {
         FileWrite(fileHandle, report);
         FileClose(fileHandle);
      }
   }
}

//+------------------------------------------------------------------+
//| Track fast market avoidance                                     |
//+------------------------------------------------------------------+
void LogFastMarketAvoidance()
{
   if (TimeCurrent() - lastAvoidanceLog > 60)
   {
      fastMarketAvoidanceCount++;
      Print("FAST_MARKET_AVOIDANCE: Trade skipped due to fast market conditions. Total avoided: " + IntegerToString(fastMarketAvoidanceCount));
      lastAvoidanceLog = TimeCurrent();
   }
}

//+------------------------------------------------------------------+
//| Check for fast market conditions                                |
//+------------------------------------------------------------------+
void CheckFastMarketConditions()
{
   double atrBuffer[];
   ArrayResize(atrBuffer, VolatilityPeriod + 1);
   ArraySetAsSeries(atrBuffer, true);

   if (CopyBuffer(atrHandle, 0, 0, VolatilityPeriod + 1, atrBuffer) >= VolatilityPeriod)
   {
      currentVolatility = atrBuffer[0];
      double avgVolatility = 0;
      for (int i = 1; i <= VolatilityPeriod; i++)
      {
         avgVolatility += atrBuffer[i];
      }
      avgVolatility /= VolatilityPeriod;

      double volatilityRatio = (avgVolatility > 0) ? currentVolatility / avgVolatility : 1.0;
      double priceMovement = MathAbs(currentTick.ask - previousTick.ask) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
      priceMovementSpeed = priceMovement;

      double normalSpread = (double)SymbolInfoInteger(_Symbol, SYMBOL_SPREAD);
      spreadWideningRatio = (normalSpread > 0) ? (double)currentSpreadPoints / normalSpread : 1.0;

      double highPrices[], lowPrices[];
      ArrayResize(highPrices, PriceMovementPeriod);
      ArrayResize(lowPrices, PriceMovementPeriod);
      ArraySetAsSeries(highPrices, true);
      ArraySetAsSeries(lowPrices, true);

      if (CopyHigh(_Symbol, _Period, 0, PriceMovementPeriod, highPrices) == PriceMovementPeriod &&
          CopyLow(_Symbol, _Period, 0, PriceMovementPeriod, lowPrices) == PriceMovementPeriod)
      {
         double recentRange = (highPrices[0] - lowPrices[PriceMovementPeriod - 1]) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         double avgRange = 0;

         for (int i = 0; i < PriceMovementPeriod; i++)
         {
            avgRange += (highPrices[i] - lowPrices[i]) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         }
         avgRange /= PriceMovementPeriod;

         double rangeRatio = (avgRange > 0) ? recentRange / avgRange : 1.0;

         bool volatileMarket = volatilityRatio > VolatilityThreshold;
         bool fastPriceMove = priceMovementSpeed > FastMovePipsThreshold;
         bool wideSpread = spreadWideningRatio > 2.0;
         bool largeRange = rangeRatio > 2.0;

         isFastMarket = volatileMarket || fastPriceMove || wideSpread || largeRange;

         if (isFastMarket && (TimeCurrent() - lastFastMarketAlert > 300))
         {
            string alertMsg = "FAST MARKET DETECTED!\n";
            alertMsg += "Volatility: " + DoubleToString(volatilityRatio, 2) + "x normal\n";
            alertMsg += "Price Move: " + DoubleToString(priceMovementSpeed, 1) + " pips\n";
            alertMsg += "Spread: " + DoubleToString(spreadWideningRatio, 2) + "x normal\n";
            alertMsg += "Range: " + DoubleToString(rangeRatio, 2) + "x normal";

            Alert(alertMsg);
            Print(alertMsg);
            lastFastMarketAlert = TimeCurrent();
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Enhanced Angle Calculation                                      |
//+------------------------------------------------------------------+
double CalculateEnhancedAngle()
{
   if (ArraySize(maBuffer) < AnglePeriod + 1)
      return 0;

   double currentMA = maBuffer[0];
   double previousMA = maBuffer[AnglePeriod];

   if (previousMA == 0)
      return 0;

   double percentageChange = ((currentMA - previousMA) / previousMA) * 100;
   double angle = percentageChange * 10.0;

   angleMA[angleIndex] = angle;
   angleIndex = (angleIndex + 1) % 5;

   CalculateAngleDynamics();

   return angle * 100;
}

//+------------------------------------------------------------------+
//| Calculate Angle Dynamics                                        |
//+------------------------------------------------------------------+
void CalculateAngleDynamics()
{
   if (angleMA[4] != 0)
   {
      angleSlope = (angleMA[0] - angleMA[4]) / 4.0;
   }

   if (angleMA[3] != 0 && angleMA[1] != 0)
   {
      angleAcceleration = ((angleMA[0] - angleMA[1]) - (angleMA[1] - angleMA[2]));
   }
}

//+------------------------------------------------------------------+
//| Multi-timeframe Analysis                                        |
//+------------------------------------------------------------------+
void UpdateMultiTimeframeAnalysis()
{
   double maHigherBuffer[];
   ArraySetAsSeries(maHigherBuffer, true);

   if (CopyBuffer(maHigherHandle, 0, 0, AnglePeriod + 2, maHigherBuffer) >= AnglePeriod + 2)
   {
      maHigherTF = maHigherBuffer[0];
      double previousHigherMA = maHigherBuffer[AnglePeriod];

      if (previousHigherMA != 0)
      {
         double percentageChange = ((maHigherTF - previousHigherMA) / previousHigherMA) * 100;
         angleHigherTF = percentageChange * 10.0;
      }
   }
}

//+------------------------------------------------------------------+
//| Support Resistance Analysis                                     |
//+------------------------------------------------------------------+
void UpdateSupportResistance()
{
   double high[], low[];
   ArraySetAsSeries(high, true);
   ArraySetAsSeries(low, true);

   int bars = MathMin(S_R_Lookback, 1000);

   if (CopyHigh(_Symbol, _Period, 0, bars, high) == bars &&
       CopyLow(_Symbol, _Period, 0, bars, low) == bars)
   {

      currentResistance = high[ArrayMaximum(high, 0, bars / 2)];
      currentSupport = low[ArrayMinimum(low, 0, bars / 2)];

      FindAdditionalSRLevels(high, low, bars);
   }
}

//+------------------------------------------------------------------+
//| Find Additional S/R Levels                                      |
//+------------------------------------------------------------------+
void FindAdditionalSRLevels(double &high[], double &low[], int bars)
{
   ArrayInitialize(supportLevels, 0);
   ArrayInitialize(resistanceLevels, 0);

   int supIndex = 0, resIndex = 0;

   for (int i = 10; i < bars - 10; i++)
   {
      if (high[i] > high[i - 1] && high[i] > high[i - 2] &&
          high[i] > high[i + 1] && high[i] > high[i + 2] &&
          resIndex < 5)
      {
         resistanceLevels[resIndex++] = high[i];
      }

      if (low[i] < low[i - 1] && low[i] < low[i - 2] &&
          low[i] < low[i + 1] && low[i] < low[i + 2] &&
          supIndex < 5)
      {
         supportLevels[supIndex++] = low[i];
      }
   }
}

//+------------------------------------------------------------------+
//| Market Structure Analysis                                       |
//+------------------------------------------------------------------+
void AnalyzeMarketStructure()
{
   double maSlowBuffer[1];
   if (CopyBuffer(maSlowHandle, 0, 0, 1, maSlowBuffer) < 1)
      return;
   double maSlow = maSlowBuffer[0];
   double maFast = maBuffer[0];

   isUptrend = maFast > maSlow && maBuffer[0] > maBuffer[5];
   isDowntrend = maFast < maSlow && maBuffer[0] < maBuffer[5];
   isRanging = !isUptrend && !isDowntrend;

   marketMomentum = (maBuffer[0] - maBuffer[5]) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
}

//+------------------------------------------------------------------+
//| Price Action Analysis                                           |
//+------------------------------------------------------------------+
void AnalyzePriceAction()
{
   double open[], close[];
   ArraySetAsSeries(open, true);
   ArraySetAsSeries(close, true);

   if (CopyOpen(_Symbol, _Period, 0, 10, open) == 10 &&
       CopyClose(_Symbol, _Period, 0, 10, close) == 10)
   {

      double totalBodySize = 0;
      for (int i = 0; i < 10; i++)
      {
         bodySizes[i] = MathAbs(close[i] - open[i]) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
         totalBodySize += bodySizes[i];
      }
      bodySizeAvg = totalBodySize / 10;

      hasBigCandle = bodySizes[0] > bodySizeAvg * 2;
   }
}

//+------------------------------------------------------------------+
//| Trading Session Analysis                                        |
//+------------------------------------------------------------------+
void UpdateTradingSession()
{
   MqlDateTime timeNow;
   TimeToStruct(TimeCurrent(), timeNow);
   int hour = timeNow.hour;

   isLondonSession = (hour >= 8 && hour < 17);
   isNewYorkSession = (hour >= 13 && hour < 22);
   isAsianSession = (hour >= 0 && hour < 9) || (hour >= 22 && hour <= 23);
}

//+------------------------------------------------------------------+
//| Risk Management                                                 |
//+------------------------------------------------------------------+
void CalculateRiskParameters()
{
   riskPerTrade = accountBalance * (RiskPercent / 100);
   double stopLossPoints = StopLossPips * 10;
   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);

   if (stopLossPoints > 0 && tickValue > 0)
   {
      optimalLotSize = riskPerTrade / (stopLossPoints * tickValue);
      optimalLotSize = NormalizeLotSize(optimalLotSize);
   }
   else
   {
      optimalLotSize = InpLots;
   }

   tradingLots = UseDynamicLotSize ? optimalLotSize : InpLots;
}

//+------------------------------------------------------------------+
//| Normalize Lot Size                                              |
//+------------------------------------------------------------------+
double NormalizeLotSize(double lots)
{
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double stepLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   lots = MathMax(minLot, MathMin(maxLot, lots));
   lots = MathRound(lots / stepLot) * stepLot;

   return lots;
}

//+------------------------------------------------------------------+
//| Advanced Trading Decision System                                |
//+------------------------------------------------------------------+
void AdvancedTradeDecision(double currentAngle)
{
   if (!IsTradingAllowed())
   {
      LogTradingData("Trading_Not_Allowed_Risk");
      return;
   }

   double tradeScore = CalculateTradeScore(currentAngle);
   string marketContext = GetMarketContext();

   if (tradeScore >= 80)
   {
      if (isUptrend && currentAngle > MinAngleForTrade)
      {
         if (ShouldEnterBuy(currentAngle, tradeScore))
         {
            ExecuteAdvancedTrade("BUY", tradeScore, marketContext);
         }
      }
      else if (isDowntrend && currentAngle < -MinAngleForTrade)
      {
         if (ShouldEnterSell(currentAngle, tradeScore))
         {
            ExecuteAdvancedTrade("SELL", tradeScore, marketContext);
         }
      }
   }
   else if (tradeScore >= 60)
   {
      LogTradingData("Medium_Confidence_Skip_Score_" + DoubleToString(tradeScore, 1));
   }
   else
   {
      if (numberOfBuyPositions + numberOfSellPositions > 0 && currentProfit > 10)
      {
         ClosePartialProfits(0.5);
         LogTradingData("Low_Confidence_Partial_Close");
      }
   }

   CheckExitConditions(currentAngle, tradeScore);
}

//+------------------------------------------------------------------+
//| Calculate Trade Score                                           |
//+------------------------------------------------------------------+
double CalculateTradeScore(double currentAngle)
{
   double score = 0;

   double angleScore = MathMin(MathAbs(currentAngle) / 45.0 * 30, 30);
   score += angleScore;

   if (UseMultiTimeframe)
   {
      double tfScore = IsMultiTFAligned() ? 20 : 5;
      score += tfScore;
   }

   double srScore = CalculateSRScore() * 15;
   score += srScore;

   double momentumScore = CalculateMomentumScore() * 15;
   score += momentumScore;

   double sessionScore = CalculateSessionScore() * 10;
   score += sessionScore;

   double riskScore = CalculateRiskScore() * 10;
   score += riskScore;

   if (isFastMarket)
   {
      score *= 0.5;
   }

   if (currentSpreadPoints > 15)
   {
      double spreadPenalty = (currentSpreadPoints - 15) * 0.5;
      score = MathMax(0, score - spreadPenalty);
   }

   return MathMin(score, 100);
}

//+------------------------------------------------------------------+
//| Check Multi-timeframe Alignment                                 |
//+------------------------------------------------------------------+
bool IsMultiTFAligned()
{
   if (!UseMultiTimeframe)
      return true;

   double currentAngle = CalculateEnhancedAngle();

   if ((currentAngle > MinAngleForTrade && angleHigherTF > MinAngleForTrade * 0.5) ||
       (currentAngle < -MinAngleForTrade && angleHigherTF < -MinAngleForTrade * 0.5))
   {
      return true;
   }

   return false;
}

//+------------------------------------------------------------------+
//| Calculate S/R Score                                             |
//+------------------------------------------------------------------+
double CalculateSRScore()
{
   double score = 0;
   double currentPrice = (currentTick.ask + currentTick.bid) / 2;

   double nearestSupport = FindNearestLevel(supportLevels, currentPrice, true);
   double nearestResistance = FindNearestLevel(resistanceLevels, currentPrice, false);

   double distanceToSupport = MathAbs(currentPrice - nearestSupport) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double distanceToResistance = MathAbs(currentPrice - nearestResistance) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   if (distanceToSupport > 100 && distanceToResistance > 100)
   {
      score = 0.8;
   }
   else if (distanceToSupport > 50 && distanceToResistance > 50)
   {
      score = 0.6;
   }
   else
   {
      score = 0.3;
   }

   return score;
}

//+------------------------------------------------------------------+
//| Calculate Momentum Score                                        |
//+------------------------------------------------------------------+
double CalculateMomentumScore()
{
   double score = 0;

   if (angleSlope > 0 && angleAcceleration > 0)
      score += 0.4;
   else if (angleSlope < 0 && angleAcceleration < 0)
      score += 0.4;
   else if (MathAbs(angleSlope) > 1)
      score += 0.3;
   else
      score += 0.1;

   if (MathAbs(marketMomentum) > 50)
      score += 0.3;
   else if (MathAbs(marketMomentum) > 20)
      score += 0.2;
   else
      score += 0.1;

   if (!hasBigCandle)
      score += 0.3;

   return MathMin(score, 1.0);
}

//+------------------------------------------------------------------+
//| Calculate Session Score                                         |
//+------------------------------------------------------------------+
double CalculateSessionScore()
{
   if (_Symbol == "EURUSD" || _Symbol == "GBPUSD" || _Symbol == "USDJPY")
   {
      if (isLondonSession || isNewYorkSession)
         return 0.8;
   }

   if (isAsianSession && (_Symbol == "EURUSD" || _Symbol == "GBPUSD"))
   {
      return 0.3;
   }

   return 0.6;
}

//+------------------------------------------------------------------+
//| Calculate Risk Score                                            |
//+------------------------------------------------------------------+
double CalculateRiskScore()
{
   double score = 1.0;

   if (consecutiveLosses >= 3)
      score *= 0.5;

   if (dailyLoss >= maxDailyLoss * 0.8)
      score *= 0.3;

   if (numberOfBuyPositions + numberOfSellPositions >= MaxPositions)
      score *= 0.2;

   double currentDrawdown = equityPeak - accountEquity;
   if (currentDrawdown > accountBalance * 0.05)
      score *= 0.5;

   return MathMax(score, 0.1);
}

//+------------------------------------------------------------------+
//| Check if Trading is Allowed                                     |
//+------------------------------------------------------------------+
bool IsTradingAllowed()
{
   if (dailyLoss >= maxDailyLoss)
   {
      Print("Daily loss limit reached. Trading stopped.");
      return false;
   }

   if (numberOfBuyPositions + numberOfSellPositions >= MaxPositions)
   {
      return false;
   }

   if (currentSpreadPoints > 20)
   {
      return false;
   }

   if (isFastMarket && EnableFastMarketProtection)
   {
      return false;
   }

   return true;
}

//+------------------------------------------------------------------+
//| Should Enter Buy                                                |
//+------------------------------------------------------------------+
bool ShouldEnterBuy(double angle, double score)
{
   if (numberOfBuyPositions > 0)
      return false;

   double currentPrice = currentTick.ask;
   if (currentPrice < currentSupport)
      return false;

   if (UseMultiTimeframe && angleHigherTF < MinAngleForTrade * 0.3)
      return false;

   double distanceToResistance = (currentResistance - currentPrice) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if (distanceToResistance < 30)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Should Enter Sell                                               |
//+------------------------------------------------------------------+
bool ShouldEnterSell(double angle, double score)
{
   if (numberOfSellPositions > 0)
      return false;

   double currentPrice = currentTick.bid;
   if (currentPrice > currentResistance)
      return false;

   if (UseMultiTimeframe && angleHigherTF > -MinAngleForTrade * 0.3)
      return false;

   double distanceToSupport = (currentPrice - currentSupport) / SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   if (distanceToSupport < 30)
      return false;

   return true;
}

//+------------------------------------------------------------------+
//| Execute Advanced Trade                                          |
//+------------------------------------------------------------------+
void ExecuteAdvancedTrade(string tradeType, double score, string context)
{
   double sl = 0, tp = 0;
   CalculateSLTP(tradeType, sl, tp);

   string reason = "Advanced_System_Score_" + DoubleToString(score, 1) + "_" + context;

   if (tradeType == "BUY")
   {
      if (trade.Buy(tradingLots, _Symbol, currentTick.ask, sl, tp, reason))
      {
         LogTradeExecution("BUY", reason, currentTick.ask);
         UpdateTradeStats(true);
      }
   }
   else if (tradeType == "SELL")
   {
      if (trade.Sell(tradingLots, _Symbol, currentTick.bid, sl, tp, reason))
      {
         LogTradeExecution("SELL", reason, currentTick.bid);
         UpdateTradeStats(true);
      }
   }
}

//+------------------------------------------------------------------+
//| Calculate Stop Loss and Take Profit                             |
//+------------------------------------------------------------------+
void CalculateSLTP(string tradeType, double &sl, double &tp)
{
   double point = SymbolInfoDouble(_Symbol, SYMBOL_POINT);

   if (tradeType == "BUY")
   {
      sl = currentTick.ask - (StopLossPips * 10 * point);
      tp = currentTick.ask + (TakeProfitPips * 10 * point);

      if (UseSupportResistance)
      {
         double nearestSupport = FindNearestLevel(supportLevels, currentTick.ask, true);
         if (nearestSupport > 0 && nearestSupport < sl)
         {
            sl = nearestSupport - (10 * point);
         }
      }
   }
   else if (tradeType == "SELL")
   {
      sl = currentTick.bid + (StopLossPips * 10 * point);
      tp = currentTick.bid - (TakeProfitPips * 10 * point);

      if (UseSupportResistance)
      {
         double nearestResistance = FindNearestLevel(resistanceLevels, currentTick.bid, false);
         if (nearestResistance > 0 && nearestResistance > sl)
         {
            sl = nearestResistance + (10 * point);
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Update Trailing Stops                                           |
//+------------------------------------------------------------------+
void UpdateTrailingStops()
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicnumber)
         {
            ulong ticket = posInfo.Ticket();
            double currentSL = posInfo.StopLoss();
            double openPrice = posInfo.PriceOpen();
            double newSL = currentSL;

            if (posInfo.PositionType() == POSITION_TYPE_BUY)
            {
               double trailLevel = currentTick.bid - (TrailingStopPips * 10 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
               if (trailLevel > currentSL && trailLevel > openPrice)
               {
                  newSL = trailLevel;
               }
            }
            else if (posInfo.PositionType() == POSITION_TYPE_SELL)
            {
               double trailLevel = currentTick.ask + (TrailingStopPips * 10 * SymbolInfoDouble(_Symbol, SYMBOL_POINT));
               if ((currentSL == 0 || trailLevel < currentSL) && trailLevel < openPrice)
               {
                  newSL = trailLevel;
               }
            }

            if (newSL != currentSL)
            {
               trade.PositionModify(ticket, newSL, posInfo.TakeProfit());
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Check Exit Conditions                                           |
//+------------------------------------------------------------------+
void CheckExitConditions(double angle, double score)
{
   if (score < 30 && (numberOfBuyPositions > 0 || numberOfSellPositions > 0))
   {
      if (currentProfit > 5)
      {
         CloseAllOrdersOfType("buy");
         CloseAllOrdersOfType("sell");
         LogTradeClosure("ALL", currentProfit, "Low_Confidence_Exit");
      }
   }

   if (numberOfBuyPositions > 0 && angle < -MinAngleForTrade)
   {
      CloseAllOrdersOfType("buy");
      LogTradeClosure("BUY", currentBuyProfit, "Angle_Reversal");
   }
   else if (numberOfSellPositions > 0 && angle > MinAngleForTrade)
   {
      CloseAllOrdersOfType("sell");
      LogTradeClosure("SELL", currentSellProfit, "Angle_Reversal");
   }
}

//+------------------------------------------------------------------+
//| Close Partial Profits                                           |
//+------------------------------------------------------------------+
void ClosePartialProfits(double percentage)
{
   // Simple implementation - close all positions for now
   if (percentage >= 1.0)
   {
      CloseAllOrdersOfType("buy");
      CloseAllOrdersOfType("sell");
   }
}

//+------------------------------------------------------------------+
//| Update Trade Statistics                                         |
//+------------------------------------------------------------------+
void UpdateTradeStats(bool isNewTrade)
{
   if (isNewTrade)
   {
      lastTradeTime = TimeCurrent();
   }
}

//+------------------------------------------------------------------+
//| Check Daily Reset                                               |
//+------------------------------------------------------------------+
void CheckDailyReset()
{
   datetime currentDay = iTime(_Symbol, PERIOD_D1, 0);
   if (currentDay > lastDailyReset)
   {
      dailyLoss = 0;
      lastDailyReset = currentDay;
      Print("Daily counters reset for new trading day");
   }
}

//+------------------------------------------------------------------+
//| Get Market Context                                              |
//+------------------------------------------------------------------+
string GetMarketContext()
{
   string context = "";

   if (isUptrend)
      context += "Uptrend";
   else if (isDowntrend)
      context += "Downtrend";
   else
      context += "Ranging";

   if (isFastMarket)
      context += "_FastMarket";
   if (hasBigCandle)
      context += "_BigCandle";

   if (isLondonSession)
      context += "_London";
   else if (isNewYorkSession)
      context += "_NewYork";
   else if (isAsianSession)
      context += "_Asian";

   return context;
}

//+------------------------------------------------------------------+
//| Find Nearest Level                                              |
//+------------------------------------------------------------------+
double FindNearestLevel(double &levels[], double price, bool isSupport)
{
   double nearest = 0;
   double minDistance = DBL_MAX;

   for (int i = 0; i < ArraySize(levels); i++)
   {
      if (levels[i] > 0)
      {
         double distance = MathAbs(levels[i] - price);
         if (distance < minDistance)
         {
            if ((isSupport && levels[i] < price) || (!isSupport && levels[i] > price))
            {
               minDistance = distance;
               nearest = levels[i];
            }
         }
      }
   }

   return nearest;
}

//+------------------------------------------------------------------+
//| Display Enhanced Comments                                       |
//+------------------------------------------------------------------+
void DisplayEnhancedComments(double angle)
{
   string commentText = "";
   commentText += "=== ADVANCED TRADING SYSTEM ===\n";
   commentText += "Market State: " + GetMarketContext() + "\n";
   commentText += "MA Angle: " + DoubleToString(angle, 1) + "° | Slope: " + DoubleToString(angleSlope, 2) + "\n";
   commentText += "Higher TF Angle: " + DoubleToString(angleHigherTF, 1) + "°\n";
   commentText += "Support: " + DoubleToString(currentSupport, _Digits) + " | Resistance: " + DoubleToString(currentResistance, _Digits) + "\n";
   commentText += "------------------------\n";
   commentText += "Trade Score: " + DoubleToString(CalculateTradeScore(angle), 1) + "/100\n";
   commentText += "Optimal Lots: " + DoubleToString(tradingLots, 2) + "\n";
   commentText += "Positions: " + IntegerToString(numberOfBuyPositions) + " Buy, " + IntegerToString(numberOfSellPositions) + " Sell\n";
   commentText += "Daily PnL: " + DoubleToString(dailyLoss, 2) + " | Max Daily: " + DoubleToString(maxDailyLoss, 2) + "\n";
   commentText += "Win Rate: " + DoubleToString(GetWinRate() * 100, 1) + "% | Profit Factor: " + DoubleToString(GetProfitFactor(), 2) + "\n";

   Comment(commentText);
}

//+------------------------------------------------------------------+
//| Get descriptive text for angle                                   |
//+------------------------------------------------------------------+
string GetAngleDescription(double angle)
{
   if (angle > 45)
      return "STRONG UPTREND";
   if (angle > 20)
      return "UPTREND";
   if (angle > 5)
      return "SLIGHT UPTREND";
   if (angle > -5)
      return "FLAT/RANGING";
   if (angle > -20)
      return "SLIGHT DOWNTREND";
   if (angle > -45)
      return "DOWNTREND";
   return "STRONG DOWNTREND";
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

   // Count positions and calculate profits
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

               // Track latest buy position price
               if (numberOfBuyPositions == 1)
               {
                  buyPositionPrice = PositionGetDouble(POSITION_PRICE_OPEN);
               }
            }
            else if (positionType == POSITION_TYPE_SELL)
            {
               currentSellProfit += PositionGetDouble(POSITION_PROFIT);
               numberOfSellPositions++;

               // Track latest sell position price
               if (numberOfSellPositions == 1)
               {
                  sellPositionPrice = PositionGetDouble(POSITION_PRICE_OPEN);
               }
            }
         }
      }
   }
   currentProfit = currentBuyProfit + currentSellProfit;

   // Update profit extremes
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
//| Calculate pips between two prices                                |
//+------------------------------------------------------------------+
double GetPipsBetween(double value1, double value2)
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
   double closeProfit = 0;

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
               closeProfit += PositionGetDouble(POSITION_PROFIT);

               if (orderType == POSITION_TYPE_BUY)
               {
                  if (trade.PositionClose(ticket))
                     Print("Closed BUY position: ", ticket);
                  else
                     Print("Failed to close BUY position: ", ticket, " - ", trade.ResultRetcodeDescription());
               }
               else if (orderType == POSITION_TYPE_SELL)
               {
                  if (trade.PositionClose(ticket))
                     Print("Closed SELL position: ", ticket);
                  else
                     Print("Failed to close SELL position: ", ticket, " - ", trade.ResultRetcodeDescription());
               }
            }
         }
      }
      LogTradeClosure(tradeType, closeProfit, "Strategy_Close_Signal");
   }
}