//+------------------------------------------------------------------+
//|                                               TradeSummary5D.mq5 |
//|                                      Copyright 2025, YourNameHere |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025"
#property link      "https://www.mql5.com"
#property version   "1.00"
#property indicator_chart_window
#property indicator_plots 0

// --- input parameters ---
input int InpDaysBack = 5;   // Number of days to look back

// --- structures for temporary data ---
struct PositionInfo {
   long   posId;             // unique position identifier
   string symbol;            // trading symbol
   long   magic;             // magic number of the position
   double profit;            // total profit of the position
};

struct SymbolMagicInfo {
   string symbol;            // symbol
   long   magic;             // magic number
   double totalProfit;       // sum of profits for this symbol+magic
   int    positiveTrades;    // number of positions with profit > 0
   int    negativeTrades;    // number of positions with profit < 0
};

datetime lastBarTime = 0;    // time of the last processed bar

//+------------------------------------------------------------------+
//| Custom indicator initialization function                         |
//+------------------------------------------------------------------+
int OnInit() {
   lastBarTime = iTime(_Symbol, _Period, 0);
   return(INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Custom indicator iteration function (runs on every tick)        |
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
                const int &spread[]) {

   // Detect a new candle on the current chart
   datetime currentBarTime = iTime(_Symbol, _Period, 0);
   if(currentBarTime == lastBarTime)   // same bar – nothing to do
      return(rates_total);

   lastBarTime = currentBarTime;       // remember new bar time

   // Perform the analysis on the new candle
   AnalyzeLastDays();

   return(rates_total);
}

//+------------------------------------------------------------------+
//| Scan history and display the summary                            |
//+------------------------------------------------------------------+
void AnalyzeLastDays() {
   datetime endTime   = TimeCurrent();
   datetime startTime = endTime - InpDaysBack * 24 * 60 * 60;   // last N days

   // Select history deals in the required interval
   if(!HistorySelect(startTime, endTime)) {
      Comment("Failed to select history");
      return;
   }

   int totalDeals = HistoryDealsTotal();
   if(totalDeals == 0) {
      Comment("No deals in the last ", InpDaysBack, " days.");
      return;
   }

   // --- Step 1: aggregate deals by position ID ---
   PositionInfo positions[];
   ArrayResize(positions, 0);

   for(int i = 0; i < totalDeals; i++) {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;

      long posId = HistoryDealGetInteger(ticket, DEAL_POSITION_ID);
      if(posId == 0) continue;                     // not a trade deal (deposit/withdrawal etc.)

      string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
      if(symbol == "") continue;                    // no symbol – skip

      long   magic  = HistoryDealGetInteger(ticket, DEAL_MAGIC);
      double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);

      // Look for this position in our temporary array
      bool found = false;
      for(int j = 0; j < ArraySize(positions); j++) {
         if(positions[j].posId == posId) {
            positions[j].profit += profit;          // add profit to existing position
            found = true;
            break;
         }
      }

      // If it's a new position, add it
      if(!found) {
         int idx = ArraySize(positions);
         ArrayResize(positions, idx + 1);
         positions[idx].posId  = posId;
         positions[idx].symbol = symbol;
         positions[idx].magic  = magic;
         positions[idx].profit = profit;
      }
   }

   // --- Step 2: aggregate positions by symbol + magic ---
   SymbolMagicInfo summary[];
   ArrayResize(summary, 0);

   for(int i = 0; i < ArraySize(positions); i++) {
      string sym = positions[i].symbol;
      long   mag = positions[i].magic;
      double prof = positions[i].profit;

      // Find existing entry
      int idx = -1;
      for(int j = 0; j < ArraySize(summary); j++) {
         if(summary[j].symbol == sym && summary[j].magic == mag) {
            idx = j;
            break;
         }
      }

      if(idx >= 0) {
         // Update existing group
         summary[idx].totalProfit += prof;
         if(prof > 0)
            summary[idx].positiveTrades++;
         else if(prof < 0)
            summary[idx].negativeTrades++;
      } else {
         // Create new group
         int n = ArraySize(summary);
         ArrayResize(summary, n + 1);
         summary[n].symbol        = sym;
         summary[n].magic         = mag;
         summary[n].totalProfit   = prof;
         summary[n].positiveTrades = (prof > 0) ? 1 : 0;
         summary[n].negativeTrades = (prof < 0) ? 1 : 0;
      }
   }

   // --- Step 3: build and display the result as a chart comment ---
   string out = "Last " + IntegerToString(InpDaysBack) + " days trade summary:\n";
   out += "Symbol          Magic   Profit    +Trades  -Trades\n";
   out += "-------------------------------------------------\n";

   for(int i = 0; i < ArraySize(summary); i++) {
      out += StringFormat("%-15s %6d %8.2f   %4d    %4d\n",
                          summary[i].symbol,
                          summary[i].magic,
                          summary[i].totalProfit,
                          summary[i].positiveTrades,
                          summary[i].negativeTrades);
   }

   Comment(out);
}
//+------------------------------------------------------------------+