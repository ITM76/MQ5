//+------------------------------------------------------------------+
//|                                           Scalper-v1-improved.mq5 |
//|                                         Copyright 2026, YourName |
//|                                             https://www.mql5.com |
//| 16.04.2026 - Improved breakout scalper with filters              |
//| 16.04.2026 - Added comprehensive logging system                  |
//| 16.04.2026 - Added TradeDirection filter for direction control   |
//| 16.04.2026 - Optimized: SL=2.0, TP=3.5, SHORT_ONLY (60% WR)      |
//+------------------------------------------------------------------+
#property copyright "Copyright 2026, YourName"
#property link "https://www.mql5.com"
#property version "2.03"

#include <Trade/Trade.mqh>

//=== GENERAL SETTINGS ===
input group "General Settings";
static input int InpMagicNumber = 12345;
input int MaxSpreadPoints = 15; // Max spread to allow trading
input int MaxPositions = 2;     // Max simultaneous positions

//=== RISK MANAGEMENT ===
input group "Risk Management";
input double RiskPercent = 1.0;         // Risk % per trade
input double DailyProfitTarget = 100.0; // Daily profit target ($) - 0 to disable
input double DailyLossLimit = 50.0;     // Daily loss limit ($) - 0 to disable
input double ATR_SL_Multiplier = 2.0;   // SL = ATR * this value (wider for XAUUSD)
input double ATR_TP_Multiplier = 3.5;   // TP = ATR * this value (better R:R ratio)

//=== TRAILING STOP ===
input group "Trailing Stop";
input bool UseTrailingStop = true;
input int TrailingStopPoints = 130;
input int TrailingActivation = 130; // Points in profit to activate
input int TrailingStepPoints = 10;

//=== BREAKOUT SETTINGS ===
input group "Breakout Settings";
input int LookbackBars = 50;   // Bars to find high/low
input int BreakoutBuffer = 5;  // Points beyond high/low for entry
input int ExpirationHours = 4; // Pending order expiration

//=== FILTERS ===
input group "Filters";
input bool UseTrendFilter = true;
input int TrendMA_Period = 50; // Trend MA period
input ENUM_MA_METHOD TrendMA_Method = MODE_EMA;
input bool UseRSIFilter = true;
input int RSI_Period = 14;
input int RSI_Overbought = 80; // RSI Overbought (relaxed for XAUUSD)
input int RSI_Oversold = 20;   // RSI Oversold (relaxed for XAUUSD)
input bool UseATRFilter = true;
input int ATR_Period = 14;
input double ATR_MinMultiplier = 0.3; // Min ATR for volatility (lowered)

//=== DIRECTION FILTER ===
enum ENUM_TRADE_DIRECTION
{
   TRADE_BOTH = 0,       // Both directions
   TRADE_LONG_ONLY = 1,  // Long only
   TRADE_SHORT_ONLY = 2, // Short only
   TRADE_WITH_TREND = 3  // With trend only (strict)
};
input group "Direction Filter";
input ENUM_TRADE_DIRECTION TradeDirection = TRADE_SHORT_ONLY; // Trade direction (Short has better win rate)

//=== TIME FILTER ===
input group "Time Filter";
input string Monday = "08:00-12:00,14:00-18:00";
input string Tuesday = "08:00-12:00,14:00-18:00";
input string Wednesday = "08:00-12:00,14:00-18:00";
input string Thursday = "08:00-12:00,14:00-18:00";
input string Friday = "08:00-12:00,14:00-16:00";
input string Saturday = "";
input string Sunday = "";

//=== LOGGING SETTINGS ===
input group "Logging";
input bool EnableLogging = true;    // Enable detailed logging
input bool LogToCSV = true;         // Export trades to CSV
input bool LogSignals = true;       // Log all signals (including rejected)
input bool LogFilterReasons = true; // Log why filters blocked trades
input int LogLevel = 2;             // 0=Off, 1=Errors, 2=Info, 3=Debug

//=== OBJECTS ===
CTrade trade;
CPositionInfo posInfo;
COrderInfo ordInfo;

//=== INDICATOR HANDLES ===
int h_TrendMA;
int h_RSI;
int h_ATR;

//=== TIME FILTER STRUCTURES ===
struct TimeInterval
{
   int start;
   int end;
};
struct DayIntervals
{
   TimeInterval intervals[];
};
DayIntervals g_days[7];

//=== PERFORMANCE TRACKING ===
struct TradeStats
{
   int totalTrades;
   int winningTrades;
   int losingTrades;
   double grossProfit;
   double grossLoss;
   double largestWin;
   double largestLoss;
   int consecutiveWins;
   int consecutiveLosses;
   int maxConsecutiveWins;
   int maxConsecutiveLosses;
   double totalPips;
   int longTrades;
   int shortTrades;
   int longWins;
   int shortWins;
};
TradeStats g_stats;

//=== FILTER REJECTION COUNTERS ===
struct FilterStats
{
   int spreadRejections;
   int timeRejections;
   int trendRejections;
   int rsiRejections;
   int atrRejections;
   int maxPosRejections;
   int dailyLimitRejections;
};
FilterStats g_filterStats;

//=== SIGNAL TRACKING ===
struct SignalInfo
{
   datetime time;
   string type; // "BUY" or "SELL"
   double entryPrice;
   double sl;
   double tp;
   double atr;
   double rsi;
   double maValue;
   double spread;
   string status; // "EXECUTED", "REJECTED", "PENDING"
   string rejectReason;
};

//=== GLOBAL VARIABLES ===
MqlTick currentTick;
double spread = 0;
int buyOrders = 0, sellOrders = 0;
int pendingBuyOrders = 0, pendingSellOrders = 0;
bool g_initialized = false;
bool tradeAllowed = false;
datetime g_lastBarTime = 0;
double g_dailyProfit = 0;
datetime g_dailyResetTime = 0;

// Logging
int g_logFileHandle = INVALID_HANDLE;
int g_csvFileHandle = INVALID_HANDLE;
string g_logFileName;
string g_csvFileName;
datetime g_sessionStart;

//+------------------------------------------------------------------+
//| Logging Functions                                                |
//+------------------------------------------------------------------+
void InitLogging()
{
   if (!EnableLogging)
      return;

   g_sessionStart = TimeCurrent();

   MqlDateTime dt;
   TimeToStruct(g_sessionStart, dt);

   string dateStr = StringFormat("%04d%02d%02d_%02d%02d",
                                 dt.year, dt.mon, dt.day, dt.hour, dt.min);

   // Create log file
   g_logFileName = "Scalper_Log_" + _Symbol + "_" + dateStr + ".txt";
   g_logFileHandle = FileOpen(g_logFileName, FILE_WRITE | FILE_TXT | FILE_COMMON);

   if (g_logFileHandle != INVALID_HANDLE)
   {
      FileWriteString(g_logFileHandle, "=== SCALPER v1 IMPROVED - SESSION LOG ===\n");
      FileWriteString(g_logFileHandle, "Symbol: " + _Symbol + "\n");
      FileWriteString(g_logFileHandle, "Timeframe: " + EnumToString(_Period) + "\n");
      FileWriteString(g_logFileHandle, "Session Start: " + TimeToString(g_sessionStart) + "\n");
      FileWriteString(g_logFileHandle, "Magic Number: " + IntegerToString(InpMagicNumber) + "\n");
      FileWriteString(g_logFileHandle, "==========================================\n\n");
      FileWriteString(g_logFileHandle, "--- PARAMETERS ---\n");
      FileWriteString(g_logFileHandle, "RiskPercent: " + DoubleToString(RiskPercent, 2) + "%\n");
      FileWriteString(g_logFileHandle, "ATR SL Mult: " + DoubleToString(ATR_SL_Multiplier, 2) + "\n");
      FileWriteString(g_logFileHandle, "ATR TP Mult: " + DoubleToString(ATR_TP_Multiplier, 2) + "\n");
      FileWriteString(g_logFileHandle, "Trend MA: " + IntegerToString(TrendMA_Period) + " " + EnumToString(TrendMA_Method) + "\n");
      FileWriteString(g_logFileHandle, "RSI Period: " + IntegerToString(RSI_Period) + "\n");
      FileWriteString(g_logFileHandle, "ATR Period: " + IntegerToString(ATR_Period) + "\n");
      FileWriteString(g_logFileHandle, "Lookback Bars: " + IntegerToString(LookbackBars) + "\n");
      FileWriteString(g_logFileHandle, "------------------\n\n");
   }

   // Create CSV file for trade analysis
   if (LogToCSV)
   {
      g_csvFileName = "Scalper_Trades_" + _Symbol + "_" + dateStr + ".csv";
      g_csvFileHandle = FileOpen(g_csvFileName, FILE_WRITE | FILE_CSV | FILE_COMMON, ',');

      if (g_csvFileHandle != INVALID_HANDLE)
      {
         // CSV Header
         FileWriteString(g_csvFileHandle,
                         "DateTime,Type,Status,EntryPrice,SL,TP,Lots,ATR,RSI,MA,Spread,Reason,HighLevel,LowLevel,TrendDir,Profit\n");
      }
   }

   // Initialize stats
   ZeroMemory(g_stats);
   ZeroMemory(g_filterStats);
}

void CloseLogging()
{
   if (g_logFileHandle != INVALID_HANDLE)
   {
      // Write session summary
      WriteSessionSummary();
      FileClose(g_logFileHandle);
      g_logFileHandle = INVALID_HANDLE;
   }

   if (g_csvFileHandle != INVALID_HANDLE)
   {
      FileClose(g_csvFileHandle);
      g_csvFileHandle = INVALID_HANDLE;
   }
}

void Log(int level, string message)
{
   if (!EnableLogging || level > LogLevel)
      return;

   string prefix = "";
   switch (level)
   {
   case 1:
      prefix = "[ERROR] ";
      break;
   case 2:
      prefix = "[INFO]  ";
      break;
   case 3:
      prefix = "[DEBUG] ";
      break;
   }

   string logLine = TimeToString(TimeCurrent(), TIME_DATE | TIME_SECONDS) + " " + prefix + message;

   // Print to Experts tab
   Print(logLine);

   // Write to file
   if (g_logFileHandle != INVALID_HANDLE)
   {
      FileWriteString(g_logFileHandle, logLine + "\n");
      FileFlush(g_logFileHandle);
   }
}

void LogSignal(SignalInfo &signal, double highLevel, double lowLevel, string trendDir)
{
   if (!EnableLogging || !LogSignals)
      return;

   string logMsg = StringFormat("SIGNAL: %s | Price=%.5f | SL=%.5f | TP=%.5f | ATR=%.1f | RSI=%.1f | Spread=%.1f | Status=%s",
                                signal.type, signal.entryPrice, signal.sl, signal.tp,
                                signal.atr / _Point, signal.rsi, signal.spread, signal.status);

   if (signal.status == "REJECTED")
      logMsg += " | Reason: " + signal.rejectReason;

   Log(2, logMsg);

   // Write to CSV
   if (LogToCSV && g_csvFileHandle != INVALID_HANDLE)
   {
      string csvLine = StringFormat("%s,%s,%s,%.5f,%.5f,%.5f,0,%.5f,%.2f,%.5f,%.1f,%s,%.5f,%.5f,%s,0\n",
                                    TimeToString(signal.time, TIME_DATE | TIME_SECONDS),
                                    signal.type, signal.status, signal.entryPrice,
                                    signal.sl, signal.tp, signal.atr, signal.rsi,
                                    signal.maValue, signal.spread, signal.rejectReason,
                                    highLevel, lowLevel, trendDir);
      FileWriteString(g_csvFileHandle, csvLine);
      FileFlush(g_csvFileHandle);
   }
}

void LogFilterRejection(string filterName, string details)
{
   if (!EnableLogging || !LogFilterReasons)
      return;

   Log(3, "FILTER REJECTED: " + filterName + " - " + details);
}

void LogTradeResult(ulong ticket, string type, double profit, double pips)
{
   if (!EnableLogging)
      return;

   // Update statistics
   g_stats.totalTrades++;
   g_stats.totalPips += pips;

   if (type == "BUY")
   {
      g_stats.longTrades++;
      if (profit > 0)
         g_stats.longWins++;
   }
   else
   {
      g_stats.shortTrades++;
      if (profit > 0)
         g_stats.shortWins++;
   }

   if (profit > 0)
   {
      g_stats.winningTrades++;
      g_stats.grossProfit += profit;
      g_stats.consecutiveWins++;
      g_stats.consecutiveLosses = 0;
      if (profit > g_stats.largestWin)
         g_stats.largestWin = profit;
      if (g_stats.consecutiveWins > g_stats.maxConsecutiveWins)
         g_stats.maxConsecutiveWins = g_stats.consecutiveWins;
   }
   else
   {
      g_stats.losingTrades++;
      g_stats.grossLoss += MathAbs(profit);
      g_stats.consecutiveLosses++;
      g_stats.consecutiveWins = 0;
      if (MathAbs(profit) > g_stats.largestLoss)
         g_stats.largestLoss = MathAbs(profit);
      if (g_stats.consecutiveLosses > g_stats.maxConsecutiveLosses)
         g_stats.maxConsecutiveLosses = g_stats.consecutiveLosses;
   }

   string resultStr = profit > 0 ? "WIN" : "LOSS";
   Log(2, StringFormat("TRADE CLOSED: #%d | %s | %s | Profit=%.2f | Pips=%.1f | WinRate=%.1f%%",
                       ticket, type, resultStr, profit, pips,
                       g_stats.totalTrades > 0 ? (g_stats.winningTrades * 100.0 / g_stats.totalTrades) : 0));
}

void WriteSessionSummary()
{
   if (g_logFileHandle == INVALID_HANDLE)
      return;

   double winRate = g_stats.totalTrades > 0 ? (g_stats.winningTrades * 100.0 / g_stats.totalTrades) : 0;
   double profitFactor = g_stats.grossLoss > 0 ? (g_stats.grossProfit / g_stats.grossLoss) : 0;
   double avgWin = g_stats.winningTrades > 0 ? (g_stats.grossProfit / g_stats.winningTrades) : 0;
   double avgLoss = g_stats.losingTrades > 0 ? (g_stats.grossLoss / g_stats.losingTrades) : 0;
   double expectancy = g_stats.totalTrades > 0 ? ((winRate / 100 * avgWin) - ((100 - winRate) / 100 * avgLoss)) : 0;
   double longWinRate = g_stats.longTrades > 0 ? (g_stats.longWins * 100.0 / g_stats.longTrades) : 0;
   double shortWinRate = g_stats.shortTrades > 0 ? (g_stats.shortWins * 100.0 / g_stats.shortTrades) : 0;

   FileWriteString(g_logFileHandle, "\n\n========== SESSION SUMMARY ==========\n");
   FileWriteString(g_logFileHandle, "Session End: " + TimeToString(TimeCurrent()) + "\n");
   FileWriteString(g_logFileHandle, "Duration: " + IntegerToString((TimeCurrent() - g_sessionStart) / 60) + " minutes\n\n");

   FileWriteString(g_logFileHandle, "--- TRADE STATISTICS ---\n");
   FileWriteString(g_logFileHandle, "Total Trades: " + IntegerToString(g_stats.totalTrades) + "\n");
   FileWriteString(g_logFileHandle, "Winning Trades: " + IntegerToString(g_stats.winningTrades) + "\n");
   FileWriteString(g_logFileHandle, "Losing Trades: " + IntegerToString(g_stats.losingTrades) + "\n");
   FileWriteString(g_logFileHandle, "Win Rate: " + DoubleToString(winRate, 2) + "%\n");
   FileWriteString(g_logFileHandle, "Profit Factor: " + DoubleToString(profitFactor, 2) + "\n");
   FileWriteString(g_logFileHandle, "Expectancy: $" + DoubleToString(expectancy, 2) + "\n");
   FileWriteString(g_logFileHandle, "Total Pips: " + DoubleToString(g_stats.totalPips, 1) + "\n\n");

   FileWriteString(g_logFileHandle, "--- PROFIT/LOSS ---\n");
   FileWriteString(g_logFileHandle, "Gross Profit: $" + DoubleToString(g_stats.grossProfit, 2) + "\n");
   FileWriteString(g_logFileHandle, "Gross Loss: $" + DoubleToString(g_stats.grossLoss, 2) + "\n");
   FileWriteString(g_logFileHandle, "Net Profit: $" + DoubleToString(g_stats.grossProfit - g_stats.grossLoss, 2) + "\n");
   FileWriteString(g_logFileHandle, "Largest Win: $" + DoubleToString(g_stats.largestWin, 2) + "\n");
   FileWriteString(g_logFileHandle, "Largest Loss: $" + DoubleToString(g_stats.largestLoss, 2) + "\n");
   FileWriteString(g_logFileHandle, "Average Win: $" + DoubleToString(avgWin, 2) + "\n");
   FileWriteString(g_logFileHandle, "Average Loss: $" + DoubleToString(avgLoss, 2) + "\n\n");

   FileWriteString(g_logFileHandle, "--- STREAKS ---\n");
   FileWriteString(g_logFileHandle, "Max Consecutive Wins: " + IntegerToString(g_stats.maxConsecutiveWins) + "\n");
   FileWriteString(g_logFileHandle, "Max Consecutive Losses: " + IntegerToString(g_stats.maxConsecutiveLosses) + "\n\n");

   FileWriteString(g_logFileHandle, "--- DIRECTION ANALYSIS ---\n");
   FileWriteString(g_logFileHandle, "Long Trades: " + IntegerToString(g_stats.longTrades) + " (Win Rate: " + DoubleToString(longWinRate, 1) + "%)\n");
   FileWriteString(g_logFileHandle, "Short Trades: " + IntegerToString(g_stats.shortTrades) + " (Win Rate: " + DoubleToString(shortWinRate, 1) + "%)\n\n");

   FileWriteString(g_logFileHandle, "--- FILTER REJECTIONS ---\n");
   FileWriteString(g_logFileHandle, "Spread Filter: " + IntegerToString(g_filterStats.spreadRejections) + "\n");
   FileWriteString(g_logFileHandle, "Time Filter: " + IntegerToString(g_filterStats.timeRejections) + "\n");
   FileWriteString(g_logFileHandle, "Trend Filter: " + IntegerToString(g_filterStats.trendRejections) + "\n");
   FileWriteString(g_logFileHandle, "RSI Filter: " + IntegerToString(g_filterStats.rsiRejections) + "\n");
   FileWriteString(g_logFileHandle, "ATR Filter: " + IntegerToString(g_filterStats.atrRejections) + "\n");
   FileWriteString(g_logFileHandle, "Max Positions: " + IntegerToString(g_filterStats.maxPosRejections) + "\n");
   FileWriteString(g_logFileHandle, "Daily Limit: " + IntegerToString(g_filterStats.dailyLimitRejections) + "\n");
   FileWriteString(g_logFileHandle, "=====================================\n");

   // Also write recommendations
   FileWriteString(g_logFileHandle, "\n--- OPTIMIZATION HINTS ---\n");

   if (winRate < 40)
      FileWriteString(g_logFileHandle, "! Low win rate - consider tightening entry filters\n");
   if (profitFactor < 1.0)
      FileWriteString(g_logFileHandle, "! Profit factor < 1 - system is losing money\n");
   if (g_stats.maxConsecutiveLosses > 5)
      FileWriteString(g_logFileHandle, "! High consecutive losses - consider adding drawdown protection\n");
   if (g_filterStats.spreadRejections > g_stats.totalTrades * 2)
      FileWriteString(g_logFileHandle, "! Many spread rejections - consider increasing MaxSpreadPoints or trading during lower spread times\n");
   if (g_filterStats.atrRejections > g_stats.totalTrades)
      FileWriteString(g_logFileHandle, "! Many ATR rejections - consider lowering ATR_MinMultiplier\n");
   if (longWinRate > shortWinRate + 20)
      FileWriteString(g_logFileHandle, "! Long trades perform much better - consider long-only strategy\n");
   if (shortWinRate > longWinRate + 20)
      FileWriteString(g_logFileHandle, "! Short trades perform much better - consider short-only strategy\n");
   if (avgLoss > avgWin * 2)
      FileWriteString(g_logFileHandle, "! Average loss too high - consider tighter SL or better exit strategy\n");
}

void CheckClosedTrades()
{
   static datetime lastCheck = 0;

   if (!HistorySelect(lastCheck, TimeCurrent()))
      return;

   for (int i = HistoryDealsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = HistoryDealGetTicket(i);
      if (ticket == 0)
         continue;

      datetime dealTime = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
      if (dealTime <= lastCheck)
         break;

      if (HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol)
         continue;
      if (HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagicNumber)
         continue;
      if (HistoryDealGetInteger(ticket, DEAL_ENTRY) != DEAL_ENTRY_OUT)
         continue;

      double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT) +
                      HistoryDealGetDouble(ticket, DEAL_SWAP) +
                      HistoryDealGetDouble(ticket, DEAL_COMMISSION);

      double volume = HistoryDealGetDouble(ticket, DEAL_VOLUME);
      double priceOpen = HistoryDealGetDouble(ticket, DEAL_PRICE);

      // Get position ticket to find entry price
      ulong posTicket = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);

      // Estimate pips (simplified)
      double pips = profit / (volume * 10); // Approximate for most pairs

      ENUM_DEAL_TYPE dealType = (ENUM_DEAL_TYPE)HistoryDealGetInteger(ticket, DEAL_TYPE);
      string typeStr = (dealType == DEAL_TYPE_BUY) ? "SELL" : "BUY"; // Exit type is opposite

      LogTradeResult(ticket, typeStr, profit, pips);
   }

   lastCheck = TimeCurrent();
}

//+------------------------------------------------------------------+
//| Expert initialization                                            |
//+------------------------------------------------------------------+
int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   ChartSetInteger(0, CHART_SHOW_GRID, false);

   //--- Create indicator handles
   h_TrendMA = iMA(_Symbol, PERIOD_CURRENT, TrendMA_Period, 0, TrendMA_Method, PRICE_CLOSE);
   h_RSI = iRSI(_Symbol, PERIOD_CURRENT, RSI_Period, PRICE_CLOSE);
   h_ATR = iATR(_Symbol, PERIOD_CURRENT, ATR_Period);

   if (h_TrendMA == INVALID_HANDLE || h_RSI == INVALID_HANDLE || h_ATR == INVALID_HANDLE)
   {
      Print("Failed to create indicator handles!");
      return INIT_FAILED;
   }

   //--- Parse time filter
   if (!ParseTimeFilter())
      return INIT_PARAMETERS_INCORRECT;

   g_initialized = true;
   ResetDailyStats();

   //--- Initialize logging system
   InitLogging();
   Log(2, "EA initialized on " + _Symbol + " " + EnumToString(_Period));

   Print("Scalper v1 Improved initialized successfully.");
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Expert deinitialization                                          |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   //--- Close logging and write summary
   Log(2, "EA deinitializing. Reason: " + IntegerToString(reason));
   CloseLogging();

   if (h_TrendMA != INVALID_HANDLE)
      IndicatorRelease(h_TrendMA);
   if (h_RSI != INVALID_HANDLE)
      IndicatorRelease(h_RSI);
   if (h_ATR != INVALID_HANDLE)
      IndicatorRelease(h_ATR);

   ObjectsDeleteAll(0, "SCALPER_");
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{
   if (!g_initialized)
      return;

   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Log(1, "Failed to get tick!");
      return;
   }

   spread = (currentTick.ask - currentTick.bid) / _Point;

   UpdateDailyStats();
   UpdateTradeAllowed();
   GetStatistics();

   //--- Check for closed trades and log results
   CheckClosedTrades();

   //--- Apply trailing stop if enabled
   if (UseTrailingStop && (buyOrders > 0 || sellOrders > 0))
      ApplyTrailingStopAll();

   //--- Check for new bar (process logic once per bar)
   datetime currentBarTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if (currentBarTime == g_lastBarTime)
      return;
   g_lastBarTime = currentBarTime;

   //--- Check daily limits
   if (IsDailyLimitReached())
   {
      g_filterStats.dailyLimitRejections++;
      LogFilterRejection("DailyLimit", "Daily P/L limit reached: " + DoubleToString(g_dailyProfit, 2));
      DeleteAllPendingOrders();
      return;
   }

   //--- Only trade if time filter allows
   if (!tradeAllowed)
   {
      g_filterStats.timeRejections++;
      return;
   }

   //--- Check spread
   if (spread > MaxSpreadPoints)
   {
      g_filterStats.spreadRejections++;
      LogFilterRejection("Spread", "Current: " + DoubleToString(spread, 1) + " > Max: " + IntegerToString(MaxSpreadPoints));
      return;
   }

   //--- Check max positions
   if (buyOrders + sellOrders >= MaxPositions)
   {
      g_filterStats.maxPosRejections++;
      LogFilterRejection("MaxPositions", "Current: " + IntegerToString(buyOrders + sellOrders) + " >= Max: " + IntegerToString(MaxPositions));
      return;
   }

   //--- Main trading logic
   ProcessBreakoutStrategy();

   //--- Update chart comment
   UpdateComment();
}

//+------------------------------------------------------------------+
//| Main breakout strategy                                           |
//+------------------------------------------------------------------+
void ProcessBreakoutStrategy()
{
   //--- Get indicator values
   double trendMA[], rsi[], atr[];
   ArraySetAsSeries(trendMA, true);
   ArraySetAsSeries(rsi, true);
   ArraySetAsSeries(atr, true);

   if (CopyBuffer(h_TrendMA, 0, 0, 3, trendMA) < 3)
      return;
   if (CopyBuffer(h_RSI, 0, 0, 3, rsi) < 3)
      return;
   if (CopyBuffer(h_ATR, 0, 0, 11, atr) < 11)
      return;

   double currentATR = atr[1];
   double avgATR = 0;
   for (int i = 1; i <= 10; i++)
      avgATR += atr[i];
   avgATR /= 10.0;

   //--- ATR volatility filter
   if (UseATRFilter && currentATR < avgATR * ATR_MinMultiplier)
   {
      g_filterStats.atrRejections++;
      LogFilterRejection("ATR", "Current ATR: " + DoubleToString(currentATR / _Point, 1) +
                                    " < Min: " + DoubleToString(avgATR * ATR_MinMultiplier / _Point, 1));
      return;
   }

   //--- Find breakout levels
   double highestHigh = DBL_MIN;
   double lowestLow = DBL_MAX;

   for (int i = 1; i <= LookbackBars; i++)
   {
      double high = iHigh(_Symbol, PERIOD_CURRENT, i);
      double low = iLow(_Symbol, PERIOD_CURRENT, i);
      if (high > highestHigh)
         highestHigh = high;
      if (low < lowestLow)
         lowestLow = low;
   }

   double buyLevel = highestHigh + BreakoutBuffer * _Point;
   double sellLevel = lowestLow - BreakoutBuffer * _Point;

   //--- Calculate dynamic SL/TP based on ATR
   double slPoints = currentATR * ATR_SL_Multiplier;
   double tpPoints = currentATR * ATR_TP_Multiplier;

   //--- Determine trend direction
   bool bullishTrend = (currentTick.bid > trendMA[1]);
   bool bearishTrend = (currentTick.ask < trendMA[1]);
   string trendDir = bullishTrend ? "BULLISH" : (bearishTrend ? "BEARISH" : "NEUTRAL");

   //--- Direction filter logic based on TradeDirection setting
   bool allowBuy = true, allowSell = true;

   switch (TradeDirection)
   {
   case TRADE_BOTH:
      // Allow both directions regardless of trend
      allowBuy = true;
      allowSell = true;
      break;

   case TRADE_LONG_ONLY:
      allowBuy = true;
      allowSell = false;
      break;

   case TRADE_SHORT_ONLY:
      allowBuy = false;
      allowSell = true;
      break;

   case TRADE_WITH_TREND:
      // Strict trend following - only trade in trend direction
      if (UseTrendFilter)
      {
         allowBuy = bullishTrend;
         allowSell = bearishTrend;
      }
      break;
   }

   //--- RSI filter (only if enabled)
   bool rsiAllowsBuy = true, rsiAllowsSell = true;
   if (UseRSIFilter)
   {
      rsiAllowsBuy = (rsi[1] < RSI_Overbought);
      rsiAllowsSell = (rsi[1] > RSI_Oversold);
   }

   //--- Calculate lot size
   double lotSize = CalculateLotSize(slPoints);

   //--- Prepare signal info for logging
   SignalInfo signal;
   signal.time = TimeCurrent();
   signal.atr = currentATR;
   signal.rsi = rsi[1];
   signal.maValue = trendMA[1];
   signal.spread = spread;

   //--- Place buy stop if conditions met
   if (pendingBuyOrders == 0 && buyOrders == 0 && allowBuy)
   {
      double buySL = buyLevel - slPoints;
      double buyTP = buyLevel + tpPoints;

      buyLevel = NormalizeDouble(buyLevel, _Digits);
      buySL = NormalizeDouble(buySL, _Digits);
      buyTP = NormalizeDouble(buyTP, _Digits);

      signal.type = "BUY";
      signal.entryPrice = buyLevel;
      signal.sl = buySL;
      signal.tp = buyTP;

      if (!rsiAllowsBuy && UseRSIFilter)
      {
         g_filterStats.rsiRejections++;
         signal.status = "REJECTED";
         signal.rejectReason = "RSI overbought (" + DoubleToString(rsi[1], 1) + " >= " + IntegerToString(RSI_Overbought) + ")";
         LogSignal(signal, highestHigh, lowestLow, trendDir);
      }
      else if (buyLevel <= currentTick.ask)
      {
         signal.status = "REJECTED";
         signal.rejectReason = "Invalid price (buyLevel <= ask)";
         LogSignal(signal, highestHigh, lowestLow, trendDir);
      }
      else
      {
         signal.status = "PENDING";
         signal.rejectReason = "";
         LogSignal(signal, highestHigh, lowestLow, trendDir);

         DeletePendingOrdersOfType(ORDER_TYPE_BUY_STOP);
         ExecutePendingOrder("buyStop", buyLevel, lotSize, buySL, buyTP);
         Log(2, StringFormat("BUY STOP PLACED | Entry=%.5f | SL=%.5f | TP=%.5f | Lots=%.2f | ATR=%.1f | RSI=%.1f | Trend=%s",
                             buyLevel, buySL, buyTP, lotSize, currentATR / _Point, rsi[1], trendDir));
      }
   }
   else if (pendingBuyOrders == 0 && buyOrders == 0 && !allowBuy)
   {
      // Log direction rejection
      signal.type = "BUY";
      signal.entryPrice = buyLevel;
      signal.sl = buyLevel - slPoints;
      signal.tp = buyLevel + tpPoints;
      signal.status = "REJECTED";

      if (TradeDirection == TRADE_SHORT_ONLY)
         signal.rejectReason = "Direction filter (Short only mode)";
      else if (TradeDirection == TRADE_WITH_TREND && !bullishTrend)
         signal.rejectReason = "Trend filter (price below MA in WITH_TREND mode)";
      else
         signal.rejectReason = "Direction filter";

      g_filterStats.trendRejections++;
      LogSignal(signal, highestHigh, lowestLow, trendDir);
   }

   //--- Place sell stop if conditions met
   if (pendingSellOrders == 0 && sellOrders == 0 && allowSell)
   {
      double sellSL = sellLevel + slPoints;
      double sellTP = sellLevel - tpPoints;

      sellLevel = NormalizeDouble(sellLevel, _Digits);
      sellSL = NormalizeDouble(sellSL, _Digits);
      sellTP = NormalizeDouble(sellTP, _Digits);

      signal.type = "SELL";
      signal.entryPrice = sellLevel;
      signal.sl = sellSL;
      signal.tp = sellTP;

      if (!rsiAllowsSell && UseRSIFilter)
      {
         g_filterStats.rsiRejections++;
         signal.status = "REJECTED";
         signal.rejectReason = "RSI oversold (" + DoubleToString(rsi[1], 1) + " <= " + IntegerToString(RSI_Oversold) + ")";
         LogSignal(signal, highestHigh, lowestLow, trendDir);
      }
      else if (sellLevel >= currentTick.bid)
      {
         signal.status = "REJECTED";
         signal.rejectReason = "Invalid price (sellLevel >= bid)";
         LogSignal(signal, highestHigh, lowestLow, trendDir);
      }
      else
      {
         signal.status = "PENDING";
         signal.rejectReason = "";
         LogSignal(signal, highestHigh, lowestLow, trendDir);

         DeletePendingOrdersOfType(ORDER_TYPE_SELL_STOP);
         ExecutePendingOrder("sellStop", sellLevel, lotSize, sellSL, sellTP);
         Log(2, StringFormat("SELL STOP PLACED | Entry=%.5f | SL=%.5f | TP=%.5f | Lots=%.2f | ATR=%.1f | RSI=%.1f | Trend=%s",
                             sellLevel, sellSL, sellTP, lotSize, currentATR / _Point, rsi[1], trendDir));
      }
   }
   else if (pendingSellOrders == 0 && sellOrders == 0 && !allowSell)
   {
      // Log direction rejection
      signal.type = "SELL";
      signal.entryPrice = sellLevel;
      signal.sl = sellLevel + slPoints;
      signal.tp = sellLevel - tpPoints;
      signal.status = "REJECTED";

      if (TradeDirection == TRADE_LONG_ONLY)
         signal.rejectReason = "Direction filter (Long only mode)";
      else if (TradeDirection == TRADE_WITH_TREND && !bearishTrend)
         signal.rejectReason = "Trend filter (price above MA in WITH_TREND mode)";
      else
         signal.rejectReason = "Direction filter";

      g_filterStats.trendRejections++;
      LogSignal(signal, highestHigh, lowestLow, trendDir);
   }

   //--- Draw levels on chart
   DrawBreakoutLevels(highestHigh, lowestLow, buyLevel, sellLevel);
}

//+------------------------------------------------------------------+
//| Calculate lot size based on risk                                 |
//+------------------------------------------------------------------+
double CalculateLotSize(double slPoints)
{
   double equity = AccountInfoDouble(ACCOUNT_EQUITY);
   double riskAmount = equity * RiskPercent / 100.0;

   double tickValue = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double pointValue = tickValue * _Point / tickSize;

   double slInPoints = slPoints / _Point;
   double lotSize = riskAmount / (slInPoints * pointValue);

   // Normalize to broker requirements
   double minLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double maxLot = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lotStep = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);

   lotSize = MathFloor(lotSize / lotStep) * lotStep;
   lotSize = MathMax(minLot, MathMin(maxLot, lotSize));

   return lotSize;
}

//+------------------------------------------------------------------+
//| Execute pending order                                            |
//+------------------------------------------------------------------+
void ExecutePendingOrder(string orderType, double price, double lots, double sl, double tp)
{
   datetime expiration = TimeCurrent() + ExpirationHours * 3600;

   if (orderType == "buyStop")
   {
      if (trade.BuyStop(lots, price, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiration))
      {
         Log(2, StringFormat("BuyStop ORDER PLACED | Ticket=%d | Price=%.5f | SL=%.5f | TP=%.5f | Lots=%.2f",
                             trade.ResultOrder(), price, sl, tp, lots));
      }
      else
      {
         Log(1, "BuyStop FAILED: " + trade.ResultRetcodeDescription() + " | Price=" + DoubleToString(price, _Digits));
      }
   }
   else if (orderType == "sellStop")
   {
      if (trade.SellStop(lots, price, _Symbol, sl, tp, ORDER_TIME_SPECIFIED, expiration))
      {
         Log(2, StringFormat("SellStop ORDER PLACED | Ticket=%d | Price=%.5f | SL=%.5f | TP=%.5f | Lots=%.2f",
                             trade.ResultOrder(), price, sl, tp, lots));
      }
      else
      {
         Log(1, "SellStop FAILED: " + trade.ResultRetcodeDescription() + " | Price=" + DoubleToString(price, _Digits));
      }
   }
}

//+------------------------------------------------------------------+
//| Apply trailing stop to all positions                             |
//+------------------------------------------------------------------+
void ApplyTrailingStopAll()
{
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (!posInfo.SelectByIndex(i))
         continue;
      if (posInfo.Symbol() != _Symbol || posInfo.Magic() != InpMagicNumber)
         continue;

      ulong ticket = posInfo.Ticket();
      double openPrice = posInfo.PriceOpen();
      double stopLoss = posInfo.StopLoss();
      double takeProfit = posInfo.TakeProfit();
      long posType = posInfo.PositionType();

      if (posType == POSITION_TYPE_BUY)
      {
         double newSL = currentTick.bid - TrailingStopPoints * _Point;
         if ((currentTick.bid - openPrice) > TrailingActivation * _Point)
         {
            if (stopLoss == 0 || newSL > stopLoss + TrailingStepPoints * _Point)
            {
               if (trade.PositionModify(ticket, newSL, takeProfit))
                  Print("Trailing SL moved for BUY #", ticket, " to ", newSL);
            }
         }
      }
      else if (posType == POSITION_TYPE_SELL)
      {
         double newSL = currentTick.ask + TrailingStopPoints * _Point;
         if ((openPrice - currentTick.ask) > TrailingActivation * _Point)
         {
            if (stopLoss == 0 || newSL < stopLoss - TrailingStepPoints * _Point)
            {
               if (trade.PositionModify(ticket, newSL, takeProfit))
                  Print("Trailing SL moved for SELL #", ticket, " to ", newSL);
            }
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Get statistics                                                   |
//+------------------------------------------------------------------+
void GetStatistics()
{
   buyOrders = 0;
   sellOrders = 0;
   pendingBuyOrders = 0;
   pendingSellOrders = 0;

   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
         {
            if (posInfo.PositionType() == POSITION_TYPE_BUY)
               buyOrders++;
            else if (posInfo.PositionType() == POSITION_TYPE_SELL)
               sellOrders++;
         }
      }
   }

   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol && ordInfo.Magic() == InpMagicNumber)
         {
            ENUM_ORDER_TYPE type = ordInfo.OrderType();
            if (type == ORDER_TYPE_BUY_STOP || type == ORDER_TYPE_BUY_LIMIT)
               pendingBuyOrders++;
            else if (type == ORDER_TYPE_SELL_STOP || type == ORDER_TYPE_SELL_LIMIT)
               pendingSellOrders++;
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Delete pending orders of specific type                           |
//+------------------------------------------------------------------+
void DeletePendingOrdersOfType(ENUM_ORDER_TYPE orderType)
{
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol && ordInfo.Magic() == InpMagicNumber &&
             ordInfo.OrderType() == orderType)
         {
            trade.OrderDelete(ordInfo.Ticket());
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Delete all pending orders                                        |
//+------------------------------------------------------------------+
void DeleteAllPendingOrders()
{
   for (int i = OrdersTotal() - 1; i >= 0; i--)
   {
      if (ordInfo.SelectByIndex(i))
      {
         if (ordInfo.Symbol() == _Symbol && ordInfo.Magic() == InpMagicNumber)
         {
            trade.OrderDelete(ordInfo.Ticket());
         }
      }
   }
}

//+------------------------------------------------------------------+
//| Daily stats management                                           |
//+------------------------------------------------------------------+
void ResetDailyStats()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;
   g_dailyResetTime = StructToTime(dt);
   g_dailyProfit = 0;
}

void UpdateDailyStats()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   dt.hour = 0;
   dt.min = 0;
   dt.sec = 0;
   datetime todayStart = StructToTime(dt);

   if (todayStart > g_dailyResetTime)
      ResetDailyStats();

   // Calculate today's closed profit
   g_dailyProfit = 0;
   if (HistorySelect(g_dailyResetTime, TimeCurrent()))
   {
      for (int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong ticket = HistoryDealGetTicket(i);
         if (ticket == 0)
            continue;
         if (HistoryDealGetString(ticket, DEAL_SYMBOL) != _Symbol)
            continue;
         if (HistoryDealGetInteger(ticket, DEAL_MAGIC) != InpMagicNumber)
            continue;
         if (HistoryDealGetInteger(ticket, DEAL_ENTRY) != DEAL_ENTRY_OUT)
            continue;

         g_dailyProfit += HistoryDealGetDouble(ticket, DEAL_PROFIT) +
                          HistoryDealGetDouble(ticket, DEAL_SWAP) +
                          HistoryDealGetDouble(ticket, DEAL_COMMISSION);
      }
   }

   // Add floating P/L
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      if (posInfo.SelectByIndex(i))
      {
         if (posInfo.Symbol() == _Symbol && posInfo.Magic() == InpMagicNumber)
            g_dailyProfit += posInfo.Profit() + posInfo.Swap();
      }
   }
}

bool IsDailyLimitReached()
{
   if (DailyProfitTarget > 0 && g_dailyProfit >= DailyProfitTarget)
   {
      Print("Daily profit target reached: ", g_dailyProfit);
      return true;
   }
   if (DailyLossLimit > 0 && g_dailyProfit <= -DailyLossLimit)
   {
      Print("Daily loss limit reached: ", g_dailyProfit);
      return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| Time filter functions                                            |
//+------------------------------------------------------------------+
bool ParseTimeFilter()
{
   string days[7] = {Monday, Tuesday, Wednesday, Thursday, Friday, Saturday, Sunday};

   for (int day = 0; day < 7; day++)
   {
      string str = days[day];
      if (StringLen(str) == 0)
      {
         ArrayResize(g_days[day].intervals, 0);
         continue;
      }

      string parts[];
      int num_parts = StringSplit(str, ',', parts);
      if (num_parts <= 0)
      {
         PrintFormat("Error: Invalid time format for day %d", day);
         return false;
      }

      ArrayResize(g_days[day].intervals, num_parts);

      for (int i = 0; i < num_parts; i++)
      {
         StringTrimLeft(parts[i]);
         StringTrimRight(parts[i]);

         int dash_pos = StringFind(parts[i], "-");
         if (dash_pos == -1)
            return false;

         string start_str = StringSubstr(parts[i], 0, dash_pos);
         string end_str = StringSubstr(parts[i], dash_pos + 1);

         int sh, sm, eh, em;
         if (!ParseTime(start_str, sh, sm) || !ParseTime(end_str, eh, em))
            return false;

         g_days[day].intervals[i].start = sh * 60 + sm;
         g_days[day].intervals[i].end = eh * 60 + em;
      }
   }
   return true;
}

bool ParseTime(string time_str, int &hour, int &minute)
{
   StringTrimLeft(time_str);
   StringTrimRight(time_str);
   int colon = StringFind(time_str, ":");
   if (colon == -1)
      return false;
   hour = (int)StringToInteger(StringSubstr(time_str, 0, colon));
   minute = (int)StringToInteger(StringSubstr(time_str, colon + 1));
   return (hour >= 0 && hour <= 23 && minute >= 0 && minute <= 59);
}

void UpdateTradeAllowed()
{
   MqlDateTime dt;
   TimeToStruct(TimeCurrent(), dt);
   int day_index = (dt.day_of_week == 0) ? 6 : dt.day_of_week - 1;
   int minutes = dt.hour * 60 + dt.min;

   tradeAllowed = false;
   int num = ArraySize(g_days[day_index].intervals);
   for (int i = 0; i < num; i++)
   {
      if (minutes >= g_days[day_index].intervals[i].start &&
          minutes < g_days[day_index].intervals[i].end)
      {
         tradeAllowed = true;
         break;
      }
   }
}

//+------------------------------------------------------------------+
//| Draw breakout levels                                             |
//+------------------------------------------------------------------+
void DrawBreakoutLevels(double high, double low, double buyLevel, double sellLevel)
{
   long chartId = ChartID();

   // High line
   string highLine = "SCALPER_HIGH";
   if (ObjectFind(chartId, highLine) < 0)
      ObjectCreate(chartId, highLine, OBJ_HLINE, 0, 0, high);
   else
      ObjectSetDouble(chartId, highLine, OBJPROP_PRICE, high);
   ObjectSetInteger(chartId, highLine, OBJPROP_COLOR, clrDodgerBlue);
   ObjectSetInteger(chartId, highLine, OBJPROP_STYLE, STYLE_DOT);

   // Low line
   string lowLine = "SCALPER_LOW";
   if (ObjectFind(chartId, lowLine) < 0)
      ObjectCreate(chartId, lowLine, OBJ_HLINE, 0, 0, low);
   else
      ObjectSetDouble(chartId, lowLine, OBJPROP_PRICE, low);
   ObjectSetInteger(chartId, lowLine, OBJPROP_COLOR, clrOrangeRed);
   ObjectSetInteger(chartId, lowLine, OBJPROP_STYLE, STYLE_DOT);
}

//+------------------------------------------------------------------+
//| Update chart comment                                             |
//+------------------------------------------------------------------+
void UpdateComment()
{
   double atr[];
   ArraySetAsSeries(atr, true);
   int atrCopied = CopyBuffer(h_ATR, 0, 0, 2, atr);

   double rsi[];
   ArraySetAsSeries(rsi, true);
   int rsiCopied = CopyBuffer(h_RSI, 0, 0, 2, rsi);

   string atrStr = (atrCopied >= 2) ? DoubleToString(atr[1] / _Point, 0) : "N/A";
   string rsiStr = (rsiCopied >= 2) ? DoubleToString(rsi[1], 1) : "N/A";

   double winRate = g_stats.totalTrades > 0 ? (g_stats.winningTrades * 100.0 / g_stats.totalTrades) : 0;
   double netProfit = g_stats.grossProfit - g_stats.grossLoss;
   double profitFactor = g_stats.grossLoss > 0 ? (g_stats.grossProfit / g_stats.grossLoss) : 0;

   string comment = "";
   comment += "=== SCALPER v1 IMPROVED ===\n";
   comment += "Trade Allowed: " + (tradeAllowed ? "YES" : "NO") + "\n";
   comment += "Spread: " + IntegerToString((int)spread) + " pts\n";
   comment += "Buy Orders: " + IntegerToString(buyOrders) + " | Pending: " + IntegerToString(pendingBuyOrders) + "\n";
   comment += "Sell Orders: " + IntegerToString(sellOrders) + " | Pending: " + IntegerToString(pendingSellOrders) + "\n";
   comment += "ATR: " + atrStr + " pts | RSI: " + rsiStr + "\n";
   comment += "===== SESSION STATS =====\n";
   comment += "Trades: " + IntegerToString(g_stats.totalTrades) +
              " (W:" + IntegerToString(g_stats.winningTrades) +
              " L:" + IntegerToString(g_stats.losingTrades) + ")\n";
   comment += "Win Rate: " + DoubleToString(winRate, 1) + "% | PF: " + DoubleToString(profitFactor, 2) + "\n";
   comment += "Daily P/L: $" + DoubleToString(g_dailyProfit, 2) + "\n";
   comment += "Session Net: $" + DoubleToString(netProfit, 2) + "\n";
   comment += "===== REJECTIONS =====\n";
   comment += "Spread:" + IntegerToString(g_filterStats.spreadRejections) +
              " Time:" + IntegerToString(g_filterStats.timeRejections) +
              " Trend:" + IntegerToString(g_filterStats.trendRejections) + "\n";
   comment += "RSI:" + IntegerToString(g_filterStats.rsiRejections) +
              " ATR:" + IntegerToString(g_filterStats.atrRejections) +
              " MaxPos:" + IntegerToString(g_filterStats.maxPosRejections) + "\n";
   comment += "===========================";

   Comment(comment);
}
//+------------------------------------------------------------------+
