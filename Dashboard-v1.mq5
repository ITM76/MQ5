//+------------------------------------------------------------------+
//|                                               WeeklyStatsDashboard.mq5 |
//|                                     Copyright 2023, Your Company |
//|                                          https://www.yoursite.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2023, Your Company"
#property link      "https://www.yoursite.com"
#property version   "1.00"
#property description "Weekly Trade Statistics Dashboard by Day and Currency"
#property indicator_chart_window
#property indicator_plots 0

//+------------------------------------------------------------------+
//| Input parameters                                                 |
//+------------------------------------------------------------------+
input color   BackgroundColor = clrBlack;          // Background Color
input color   TextColor = clrWhite;                // Text Color
input color   PositiveColor = clrLimeGreen;        // Positive Profit Color
input color   NegativeColor = clrRed;              // Negative Profit Color
input color   HeaderColor = clrDarkBlue;           // Header Color
input int     FontSize = 8;                        // Font Size
input string  FontFamily = "Consolas";             // Font Family
input int     UpdateInterval = 5;                  // Update Interval (seconds)

//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
int            totalRows = 0;
int            totalCols = 0;
string         symbols[];
datetime       weekStart;
datetime       weekEnd;
bool           initComplete = false;

//+------------------------------------------------------------------+
//| Trade Statistics Structure                                       |
//+------------------------------------------------------------------+
struct TradeStats
  {
   int         tradesCount;
   double      totalProfit;
   double      totalVolume;
   int         winningTrades;
   int         losingTrades;
   double      maxProfit;
   double      maxLoss;
   double      averageProfit;
  };

//+------------------------------------------------------------------+
//| Day Statistics Structure                                         |
//+------------------------------------------------------------------+
struct DayStats
  {
   TradeStats  stats[];
   double      dayTotalProfit;
   int         dayTotalTrades;
   int         winningTrades;
   int         losingTrades;
  };

DayStats dayStats[7];  // 0=Sunday, 1=Monday, ..., 6=Saturday

//+------------------------------------------------------------------+
//| Custom initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
  {
// Set timer for updates
   EventSetTimer(UpdateInterval);
   
// Calculate current week
   CalculateWeek();
   
// Get all symbols from Market Watch
   GetMarketWatchSymbols();
   
// Initialize day statistics arrays
   for(int i=0; i<7; i++)
     {
      ArrayResize(dayStats[i].stats, ArraySize(symbols));
      for(int j=0; j<ArraySize(symbols); j++)
        {
         dayStats[i].stats[j].tradesCount = 0;
         dayStats[i].stats[j].totalProfit = 0;
         dayStats[i].stats[j].totalVolume = 0;
         dayStats[i].stats[j].winningTrades = 0;
         dayStats[i].stats[j].losingTrades = 0;
         dayStats[i].stats[j].maxProfit = -1000000;
         dayStats[i].stats[j].maxLoss = 1000000;
         dayStats[i].stats[j].averageProfit = 0;
        }
      dayStats[i].dayTotalProfit = 0;
      dayStats[i].dayTotalTrades = 0;
      dayStats[i].winningTrades = 0;
      dayStats[i].losingTrades = 0;
     }
   
// Create dashboard
   CreateDashboard();
   
// Update statistics
   UpdateStatistics();
   
   initComplete = true;
   
   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Timer function                                                   |
//+------------------------------------------------------------------+
void OnTimer()
  {
   UpdateStatistics();
   RedrawDashboard();
  }

//+------------------------------------------------------------------+
//| Chart event handler                                              |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
  {
// Handle button clicks
   if(id == CHARTEVENT_OBJECT_CLICK)
     {
      if(StringFind(sparam, "btn_", 0) != -1)
        {
         HandleButtonClick(sparam);
        }
     }
  }

//+------------------------------------------------------------------+
//| Calculate current week dates                                     |
//+------------------------------------------------------------------+
void CalculateWeek()
  {
   MqlDateTime today;
   TimeCurrent(today);
   
// Find Monday of current week
   int daysSinceMonday = today.day_of_week - 1;
   if(daysSinceMonday < 0) daysSinceMonday = 6; // Sunday case
   
   weekStart = TimeCurrent() - (daysSinceMonday * 86400);
   
// Set to Monday 00:00
   MqlDateTime monday;
   TimeToStruct(weekStart, monday);
   monday.hour = 0;
   monday.min = 0;
   monday.sec = 0;
   weekStart = StructToTime(monday);
   
// Sunday 23:59:59
   weekEnd = weekStart + (6 * 86400) + 86399;
  }

//+------------------------------------------------------------------+
//| Get symbols from Market Watch                                    |
//+------------------------------------------------------------------+
void GetMarketWatchSymbols()
  {
   int count = SymbolsTotal(true);
   ArrayResize(symbols, count);
   
   for(int i=0; i<count; i++)
     {
      symbols[i] = SymbolName(i, true);
     }
   
   Print("Found ", count, " symbols in Market Watch");
  }

//+------------------------------------------------------------------+
//| Update statistics from trade history                             |
//+------------------------------------------------------------------+
void UpdateStatistics()
  {
// Reset statistics
   for(int day=0; day<7; day++)
     {
      for(int sym=0; sym<ArraySize(symbols); sym++)
        {
         dayStats[day].stats[sym].tradesCount = 0;
         dayStats[day].stats[sym].totalProfit = 0;
         dayStats[day].stats[sym].totalVolume = 0;
         dayStats[day].stats[sym].winningTrades = 0;
         dayStats[day].stats[sym].losingTrades = 0;
         dayStats[day].stats[sym].maxProfit = -1000000;
         dayStats[day].stats[sym].maxLoss = 1000000;
         dayStats[day].stats[sym].averageProfit = 0;
        }
      dayStats[day].dayTotalProfit = 0;
      dayStats[day].dayTotalTrades = 0;
      dayStats[day].winningTrades = 0;
      dayStats[day].losingTrades = 0;
     }
   
// Get trade history for current week
   HistorySelect(weekStart, weekEnd);
   int totalDeals = HistoryDealsTotal();
   
   Print("Checking ", totalDeals, " deals in history from ", TimeToString(weekStart), " to ", TimeToString(weekEnd));
   
   for(int i=0; i<totalDeals; i++)
     {
      ulong ticket = HistoryDealGetTicket(i);
      if(ticket == 0) continue;
      
      // Check if it's a trade (not deposit/withdrawal)
      long type = HistoryDealGetInteger(ticket, DEAL_TYPE);
      if(type == DEAL_TYPE_BUY || type == DEAL_TYPE_SELL)
        {
         string symbol = HistoryDealGetString(ticket, DEAL_SYMBOL);
         double profit = HistoryDealGetDouble(ticket, DEAL_PROFIT);
         double volume = HistoryDealGetDouble(ticket, DEAL_VOLUME);
         datetime time = (datetime)HistoryDealGetInteger(ticket, DEAL_TIME);
         
         // Find day of week (0=Sunday, 1=Monday, ..., 6=Saturday)
         MqlDateTime dt;
         TimeToStruct(time, dt);
         int dayOfWeek = dt.day_of_week;
         
         // Find symbol index
         int symIndex = -1;
         for(int j=0; j<ArraySize(symbols); j++)
           {
            if(symbols[j] == symbol)
              {
               symIndex = j;
               break;
              }
           }
         
         // If symbol not in Market Watch, add it
         if(symIndex == -1)
           {
            int size = ArraySize(symbols);
            ArrayResize(symbols, size + 1);
            symbols[size] = symbol;
            symIndex = size;
            
            // Resize stats arrays for all days
            for(int d=0; d<7; d++)
              {
               ArrayResize(dayStats[d].stats, size + 1);
               // Initialize new element
               dayStats[d].stats[symIndex].tradesCount = 0;
               dayStats[d].stats[symIndex].totalProfit = 0;
               dayStats[d].stats[symIndex].totalVolume = 0;
               dayStats[d].stats[symIndex].winningTrades = 0;
               dayStats[d].stats[symIndex].losingTrades = 0;
               dayStats[d].stats[symIndex].maxProfit = -1000000;
               dayStats[d].stats[symIndex].maxLoss = 1000000;
               dayStats[d].stats[symIndex].averageProfit = 0;
              }
           }
         
         // Update statistics
         dayStats[dayOfWeek].stats[symIndex].tradesCount++;
         dayStats[dayOfWeek].stats[symIndex].totalProfit += profit;
         dayStats[dayOfWeek].stats[symIndex].totalVolume += volume;
         
         if(profit > 0)
           {
            dayStats[dayOfWeek].stats[symIndex].winningTrades++;
            dayStats[dayOfWeek].winningTrades++;
           }
         else if(profit < 0)
           {
            dayStats[dayOfWeek].stats[symIndex].losingTrades++;
            dayStats[dayOfWeek].losingTrades++;
           }
         
         if(profit > dayStats[dayOfWeek].stats[symIndex].maxProfit)
            dayStats[dayOfWeek].stats[symIndex].maxProfit = profit;
         
         if(profit < dayStats[dayOfWeek].stats[symIndex].maxLoss)
            dayStats[dayOfWeek].stats[symIndex].maxLoss = profit;
         
         // Update day totals
         dayStats[dayOfWeek].dayTotalProfit += profit;
         dayStats[dayOfWeek].dayTotalTrades++;
        }
     }
   
// Calculate averages
   for(int day=0; day<7; day++)
     {
      for(int sym=0; sym<ArraySize(symbols); sym++)
        {
         if(dayStats[day].stats[sym].tradesCount > 0)
           {
            dayStats[day].stats[sym].averageProfit = dayStats[day].stats[sym].totalProfit / dayStats[day].stats[sym].tradesCount;
           }
        }
     }
  }

//+------------------------------------------------------------------+
//| Create dashboard                                                 |
//+------------------------------------------------------------------+
void CreateDashboard()
  {
// Remove existing objects
   ObjectsDeleteAll(0, "dashboard_");
   ObjectsDeleteAll(0, "btn_");
   
// Create background
   CreateRectLabel("dashboard_bg", 10, 20, 1200, 700, BackgroundColor);
   
// Create headers
   CreateHeaders();
   
// Create symbol rows
   CreateSymbolRows();
   
// Create totals row
   CreateTotalsRow();
   
// Create summary panel
   CreateSummaryPanel();
   
// Create control buttons
   CreateButtons();
   
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Create headers                                                   |
//+------------------------------------------------------------------+
void CreateHeaders()
  {
// Column headers
   string days[] = {"Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Week Total"};
   
   // Day headers
   for(int col=0; col<8; col++)
     {
      int x = 50 + col * 140;
      
      // Day name
      CreateTextLabel("dashboard_header_day_" + IntegerToString(col), 
                     days[col], 
                     x, 45, 
                     HeaderColor);
      
      // Trades sub-header
      CreateTextLabel("dashboard_header_trades_" + IntegerToString(col), 
                     "Trades", 
                     x, 65, 
                     clrLightGray);
      
      // Profit sub-header
      CreateTextLabel("dashboard_header_profit_" + IntegerToString(col), 
                     "Profit", 
                     x + 70, 65, 
                     clrLightGray);
     }
   
// Symbol column header
   CreateTextLabel("dashboard_header_symbol", "Symbol", 50, 45, HeaderColor);
  }

//+------------------------------------------------------------------+
//| Create symbol rows                                               |
//+------------------------------------------------------------------+
void CreateSymbolRows()
  {
   int symbolCount = ArraySize(symbols);
   
   for(int row=0; row<symbolCount; row++)
     {
      string symbol = symbols[row];
      int y = 90 + row * 25;
      
      // Symbol name
      CreateTextLabel("dashboard_symbol_" + IntegerToString(row), 
                     symbol, 
                     50, y, 
                     TextColor);
      
      // Day statistics
      for(int day=0; day<7; day++)
        {
         int x = 50 + day * 140;
         
         // Trades count
         string tradesName = "dashboard_trades_" + IntegerToString(row) + "_" + IntegerToString(day);
         color tradesColor = dayStats[day].stats[row].tradesCount > 0 ? clrYellow : TextColor;
         
         CreateTextLabel(tradesName, 
                        IntegerToString(dayStats[day].stats[row].tradesCount), 
                        x, y, 
                        tradesColor);
         
         // Profit
         string profitName = "dashboard_profit_" + IntegerToString(row) + "_" + IntegerToString(day);
         color profitColor = dayStats[day].stats[row].totalProfit >= 0 ? PositiveColor : NegativeColor;
         string profitText = DoubleToString(dayStats[day].stats[row].totalProfit, 2);
         
         CreateTextLabel(profitName, 
                        profitText, 
                        x + 70, y, 
                        profitColor);
        }
      
      // Week total for symbol
      double weekTotalProfit = 0;
      int weekTotalTrades = 0;
      
      for(int day=0; day<7; day++)
        {
         weekTotalProfit += dayStats[day].stats[row].totalProfit;
         weekTotalTrades += dayStats[day].stats[row].tradesCount;
        }
      
      // Week trades total
      int weekX = 50 + 7 * 140;
      string weekTradesName = "dashboard_week_trades_" + IntegerToString(row);
      color weekTradesColor = weekTotalTrades > 0 ? clrYellow : TextColor;
      
      CreateTextLabel(weekTradesName, 
                     IntegerToString(weekTotalTrades), 
                     weekX, y, 
                     weekTradesColor);
      
      // Week profit total
      string weekProfitName = "dashboard_week_profit_" + IntegerToString(row);
      color weekProfitColor = weekTotalProfit >= 0 ? PositiveColor : NegativeColor;
      
      CreateTextLabel(weekProfitName, 
                     DoubleToString(weekTotalProfit, 2), 
                     weekX + 70, y, 
                     weekProfitColor);
     }
  }

//+------------------------------------------------------------------+
//| Create totals row                                                |
//+------------------------------------------------------------------+
void CreateTotalsRow()
  {
   int y = 90 + ArraySize(symbols) * 25;
   
   // "Totals" label
   CreateTextLabel("dashboard_totals_label", "DAILY TOTALS", 50, y, clrGold);
   
   // Day totals
   for(int day=0; day<7; day++)
     {
      int x = 50 + day * 140;
      
      // Total trades for day
      string dayTradesName = "dashboard_day_trades_" + IntegerToString(day);
      CreateTextLabel(dayTradesName, 
                     IntegerToString(dayStats[day].dayTotalTrades), 
                     x, y, 
                     clrGold);
      
      // Total profit for day
      string dayProfitName = "dashboard_day_profit_" + IntegerToString(day);
      color dayProfitColor = dayStats[day].dayTotalProfit >= 0 ? PositiveColor : NegativeColor;
      
      CreateTextLabel(dayProfitName, 
                     DoubleToString(dayStats[day].dayTotalProfit, 2), 
                     x + 70, y, 
                     dayProfitColor);
     }
   
   // Week grand totals
   double weekGrandTotalProfit = 0;
   int weekGrandTotalTrades = 0;
   
   for(int day=0; day<7; day++)
     {
      weekGrandTotalProfit += dayStats[day].dayTotalProfit;
      weekGrandTotalTrades += dayStats[day].dayTotalTrades;
     }
   
   // Week total trades
   int weekX = 50 + 7 * 140;
   string weekGrandTradesName = "dashboard_week_grand_trades";
   CreateTextLabel(weekGrandTradesName, 
                  IntegerToString(weekGrandTotalTrades), 
                  weekX, y, 
                  clrGold);
   
   // Week total profit
   string weekGrandProfitName = "dashboard_week_grand_profit";
   color weekGrandProfitColor = weekGrandTotalProfit >= 0 ? PositiveColor : NegativeColor;
   
   CreateTextLabel(weekGrandProfitName, 
                  DoubleToString(weekGrandTotalProfit, 2), 
                  weekX + 70, y, 
                  weekGrandProfitColor);
  }

//+------------------------------------------------------------------+
//| Create summary panel                                             |
//+------------------------------------------------------------------+
void CreateSummaryPanel()
  {
   int panelY = 90 + (ArraySize(symbols) + 2) * 25;
   int summaryHeight = 100;
   
   CreateRectLabel("dashboard_summary_bg", 50, panelY, 1100, summaryHeight, clrDarkSlateGray);
   
   // Calculate statistics
   int totalTrades = 0;
   double totalProfit = 0;
   int winningDays = 0;
   int losingDays = 0;
   double bestDayProfit = -1000000;
   double worstDayProfit = 1000000;
   string bestDayName = "";
   string worstDayName = "";
   
   for(int day=0; day<7; day++)
     {
      totalTrades += dayStats[day].dayTotalTrades;
      totalProfit += dayStats[day].dayTotalProfit;
      
      if(dayStats[day].dayTotalProfit > 0)
         winningDays++;
      else if(dayStats[day].dayTotalProfit < 0)
         losingDays++;
      
      if(dayStats[day].dayTotalProfit > bestDayProfit)
        {
         bestDayProfit = dayStats[day].dayTotalProfit;
         bestDayName = GetDayName(day);
        }
      
      if(dayStats[day].dayTotalProfit < worstDayProfit)
        {
         worstDayProfit = dayStats[day].dayTotalProfit;
         worstDayName = GetDayName(day);
        }
     }
   
   double averageProfit = totalTrades > 0 ? totalProfit / totalTrades : 0;
   double winRate = (winningDays + losingDays) > 0 ? ((double)winningDays / (winningDays + losingDays)) * 100 : 0;
   
   // Summary labels
   string weekRange = TimeToString(weekStart, TIME_DATE) + " - " + TimeToString(weekEnd, TIME_DATE);
   CreateTextLabel("dashboard_summary_title", 
                  "Week Summary (" + weekRange + ")", 
                  60, panelY + 10, 
                  clrWhite);
   
   CreateTextLabel("dashboard_summary_trades", 
                  "Total Trades: " + IntegerToString(totalTrades), 
                  60, panelY + 30, 
                  clrWhite);
   
   color totalProfitColor = totalProfit >= 0 ? PositiveColor : NegativeColor;
   CreateTextLabel("dashboard_summary_profit", 
                  "Total Profit: " + DoubleToString(totalProfit, 2), 
                  60, panelY + 50, 
                  totalProfitColor);
   
   CreateTextLabel("dashboard_summary_days", 
                  "Winning Days: " + IntegerToString(winningDays) + " | Losing Days: " + IntegerToString(losingDays), 
                  250, panelY + 30, 
                  clrWhite);
   
   CreateTextLabel("dashboard_summary_winrate", 
                  "Win Rate: " + DoubleToString(winRate, 1) + "%", 
                  250, panelY + 50, 
                  clrWhite);
   
   color bestDayColor = bestDayProfit >= 0 ? PositiveColor : NegativeColor;
   color worstDayColor = worstDayProfit >= 0 ? PositiveColor : NegativeColor;
   
   CreateTextLabel("dashboard_summary_best", 
                  "Best Day: " + bestDayName + " (" + DoubleToString(bestDayProfit, 2) + ")", 
                  500, panelY + 30, 
                  bestDayColor);
   
   CreateTextLabel("dashboard_summary_worst", 
                  "Worst Day: " + worstDayName + " (" + DoubleToString(worstDayProfit, 2) + ")", 
                  500, panelY + 50, 
                  worstDayColor);
  }

//+------------------------------------------------------------------+
//| Create control buttons                                           |
//+------------------------------------------------------------------+
void CreateButtons()
  {
   int buttonY = 90 + (ArraySize(symbols) + 2) * 25 + 110;
   
   // Refresh button
   CreateButton("btn_refresh", "Refresh", 50, buttonY, 100, 30, clrRoyalBlue);
   
   // Export button
   CreateButton("btn_export", "Export CSV", 160, buttonY, 100, 30, clrForestGreen);
   
   // Previous Week button
   CreateButton("btn_prev", "< Prev Week", 270, buttonY, 100, 30, clrDarkOrange);
   
   // Next Week button
   CreateButton("btn_next", "Next Week >", 380, buttonY, 100, 30, clrDarkOrange);
   
   // Current Week button
   CreateButton("btn_current", "Current Week", 490, buttonY, 100, 30, clrDodgerBlue);
  }

//+------------------------------------------------------------------+
//| Handle button clicks                                             |
//+------------------------------------------------------------------+
void HandleButtonClick(string buttonName)
  {
   if(buttonName == "btn_refresh")
     {
      UpdateStatistics();
      RedrawDashboard();
      Print("Dashboard refreshed");
     }
   else if(buttonName == "btn_export")
     {
      ExportToCSV();
     }
   else if(buttonName == "btn_prev")
     {
      weekStart -= 7 * 86400;
      weekEnd -= 7 * 86400;
      UpdateStatistics();
      RedrawDashboard();
      Print("Previous week: ", TimeToString(weekStart), " to ", TimeToString(weekEnd));
     }
   else if(buttonName == "btn_next")
     {
      weekStart += 7 * 86400;
      weekEnd += 7 * 86400;
      UpdateStatistics();
      RedrawDashboard();
      Print("Next week: ", TimeToString(weekStart), " to ", TimeToString(weekEnd));
     }
   else if(buttonName == "btn_current")
     {
      CalculateWeek();
      UpdateStatistics();
      RedrawDashboard();
      Print("Current week: ", TimeToString(weekStart), " to ", TimeToString(weekEnd));
     }
  }

//+------------------------------------------------------------------+
//| Export to CSV                                                    |
//+------------------------------------------------------------------+
void ExportToCSV()
  {
   string filename = "WeeklyStats_" + TimeToString(TimeCurrent(), TIME_DATE|TIME_SECONDS) + ".csv";
   filename = StringReplace(filename, ":", "_");
   filename = StringReplace(filename, " ", "_");
   
   int handle = FileOpen(filename, FILE_WRITE|FILE_CSV|FILE_ANSI, ',');
   
   if(handle != INVALID_HANDLE)
     {
      // Write header
      string header = "Symbol,Sunday_Trades,Sunday_Profit,Monday_Trades,Monday_Profit," +
                     "Tuesday_Trades,Tuesday_Profit,Wednesday_Trades,Wednesday_Profit," +
                     "Thursday_Trades,Thursday_Profit,Friday_Trades,Friday_Profit," +
                     "Saturday_Trades,Saturday_Profit,Week_Total_Trades,Week_Total_Profit";
      FileWrite(handle, header);
      
      // Write data for each symbol
      for(int i=0; i<ArraySize(symbols); i++)
        {
         string line = symbols[i];
         
         for(int day=0; day<7; day++)
           {
            line += "," + IntegerToString(dayStats[day].stats[i].tradesCount) +
                    "," + DoubleToString(dayStats[day].stats[i].totalProfit, 2);
           }
         
         // Calculate week totals
         double weekTotalProfit = 0;
         int weekTotalTrades = 0;
         for(int day=0; day<7; day++)
           {
            weekTotalProfit += dayStats[day].stats[i].totalProfit;
            weekTotalTrades += dayStats[day].stats[i].tradesCount;
           }
         
         line += "," + IntegerToString(weekTotalTrades) +
                 "," + DoubleToString(weekTotalProfit, 2);
         
         FileWrite(handle, line);
        }
      
      FileClose(handle);
      
      // Create a label to show export success
      CreateTextLabel("dashboard_export_msg", 
                     "Data exported to: " + filename, 
                     50, 90 + (ArraySize(symbols) + 2) * 25 + 150, 
                     clrLime);
      
      Print("Data exported to: ", TerminalInfoString(TERMINAL_DATA_PATH) + "\\MQL5\\Files\\" + filename);
     }
   else
     {
      Print("Error creating file: ", GetLastError());
     }
  }

//+------------------------------------------------------------------+
//| Redraw dashboard                                                 |
//+------------------------------------------------------------------+
void RedrawDashboard()
  {
   ObjectsDeleteAll(0, "dashboard_");
   CreateDashboard();
   ChartRedraw();
  }

//+------------------------------------------------------------------+
//| Helper: Create rectangle label                                   |
//+------------------------------------------------------------------+
void CreateRectLabel(string name, int x, int y, int width, int height, color bgColor)
  {
   ObjectCreate(0, name, OBJ_RECTANGLE_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

//+------------------------------------------------------------------+
//| Helper: Create text label                                        |
//+------------------------------------------------------------------+
void CreateTextLabel(string name, string text, int x, int y, color textColor)
  {
   ObjectCreate(0, name, OBJ_LABEL, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetString(0, name, OBJPROP_FONT, FontFamily);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, FontSize);
   ObjectSetInteger(0, name, OBJPROP_COLOR, textColor);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_ANCHOR, ANCHOR_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, true);
   ObjectSetInteger(0, name, OBJPROP_SELECTABLE, false);
  }

//+------------------------------------------------------------------+
//| Helper: Create button                                            |
//+------------------------------------------------------------------+
void CreateButton(string name, string text, int x, int y, int width, int height, color bgColor)
  {
   ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, width);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, height);
   ObjectSetString(0, name, OBJPROP_TEXT, text);
   ObjectSetInteger(0, name, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, name, OBJPROP_BGCOLOR, bgColor);
   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 9);
  }

//+------------------------------------------------------------------+
//| Helper: Get day name                                             |
//+------------------------------------------------------------------+
string GetDayName(int dayIndex)
  {
   string days[] = {"Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"};
   return days[dayIndex];
  }

//+------------------------------------------------------------------+
//| Deinitialization function                                        |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
// Delete all objects
   ObjectsDeleteAll(0, "dashboard_");
   ObjectsDeleteAll(0, "btn_");
   
// Kill timer
   EventKillTimer();
  }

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
   return(rates_total);
  }
//+------------------------------------------------------------------+