//+------------------------------------------------------------------+
//|                                              HighLowBrackout.mq5 |
//|                                  Copyright 2022, MetaQuotes Ltd. |
//|                                             https://www.mql5.com |
//+------------------------------------------------------------------+
#property copyright "Copyright 2022, MetaQuotes Ltd."
#property link "https://www.mql5.com"
#property version "1.00"

//+------------------------------------------------------------------+
//| Include                                                          |
//+------------------------------------------------------------------+
#include <GraphicalPanel.mqh>
#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Dashboard class                                                  |
//+------------------------------------------------------------------+
class CDashboard
{
 private:
   long m_chart_id;
   int m_subwin;
   string m_name;
   int m_x;
   int m_y;
   int m_width;
   int m_height;
   color m_bg_color;
   color m_text_color;
   int m_font_size;
   string m_font;

   // Label IDs
   string m_spread_id;
   string m_lot_id;
   string m_day_profit_id;
   string m_recovery_profit_id;
   string m_buy_profit_max_id;
   string m_sell_profit_max_id;

 public:
   CDashboard(long chart_id, int subwin, int x, int y, int width, int height,
              color bg_color, color text_color, string font, int font_size);
   ~CDashboard();

   void UpdateData(int currentSpreadPoints, double lot, double dayProfit, double recoveryProfit,
                   double currentProfit, double currentBuyProfitMax, double currentSellProfitMax);
   void Delete();
};

//+------------------------------------------------------------------+
//| Constructor                                                     |
//+------------------------------------------------------------------+
CDashboard::CDashboard(long chart_id = 0, int subwin = 0, int x = 20, int y = 20, int width = 200, int height = 150,
                       color bg_color = clrDarkSlateGray, color text_color = clrWhite, string font = "Arial", int font_size = 10)
{
   m_chart_id = chart_id;
   m_subwin = subwin;
   m_x = x;
   m_y = y;
   m_width = width;
   m_height = height;
   m_bg_color = bg_color;
   m_text_color = text_color;
   m_font = font;
   m_font_size = font_size;

   // Create unique IDs for labels
   string prefix = "Dashboard_" + IntegerToString(m_chart_id) + "_";
   m_spread_id = prefix + "Spread";
   m_day_profit_id = prefix + "DayProfit";
   m_recovery_profit_id = prefix + "RecoveryProfit";
   m_buy_profit_max_id = prefix + "BuyProfitMax";
   m_sell_profit_max_id = prefix + "SellProfitMax";

   // Create background
   ObjectCreate(m_chart_id, prefix + "BG", OBJ_RECTANGLE_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XDISTANCE, m_x);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YDISTANCE, m_y);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_XSIZE, m_width);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_YSIZE, m_height);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BGCOLOR, m_bg_color);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_TYPE, BORDER_FLAT);
   ObjectSetInteger(m_chart_id, prefix + "BG", OBJPROP_BORDER_COLOR, clrSilver);

   // Create title
   ObjectCreate(m_chart_id, prefix + "Title", OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_YDISTANCE, m_y + 10);
   ObjectSetString(m_chart_id, prefix + "Title", OBJPROP_TEXT, "Trading Dashboard");
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, prefix + "Title", OBJPROP_FONTSIZE, m_font_size + 2);

   // Create data labels
   int y_offset = 40;
   int line_height = 20;

   // Spread
   ObjectCreate(m_chart_id, m_spread_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_spread_id, OBJPROP_FONTSIZE, m_font_size);

   // Lot Size
   y_offset += line_height;
   m_lot_id = prefix + "LotSize";
   ObjectCreate(m_chart_id, m_lot_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_lot_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_lot_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_lot_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_lot_id, OBJPROP_FONTSIZE, m_font_size);

   // Day Profit
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_day_profit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_FONTSIZE, m_font_size);

   // Recovery Profit
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_recovery_profit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_recovery_profit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_recovery_profit_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_recovery_profit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_recovery_profit_id, OBJPROP_FONTSIZE, m_font_size);

   // Buy Profit Max
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_buy_profit_max_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buy_profit_max_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buy_profit_max_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_buy_profit_max_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buy_profit_max_id, OBJPROP_FONTSIZE, m_font_size);

   // Sell Profit Max
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_sell_profit_max_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_FONTSIZE, m_font_size);
}

//+------------------------------------------------------------------+
//| Destructor                                                      |
//+------------------------------------------------------------------+
CDashboard::~CDashboard()
{
   Delete();
}

//+------------------------------------------------------------------+
//| Delete all objects                                              |
//+------------------------------------------------------------------+
void CDashboard::Delete()
{
   string prefix = "Dashboard_" + IntegerToString(m_chart_id) + "_";
   ObjectDelete(m_chart_id, prefix + "BG");
   ObjectDelete(m_chart_id, prefix + "Title");
   ObjectDelete(m_chart_id, m_spread_id);
   ObjectDelete(m_chart_id, m_day_profit_id);
   ObjectDelete(m_chart_id, m_recovery_profit_id);
   ObjectDelete(m_chart_id, m_buy_profit_max_id);
   ObjectDelete(m_chart_id, m_sell_profit_max_id);
}

//+------------------------------------------------------------------+
//| Update data on the dashboard                                    |
//+------------------------------------------------------------------+
void CDashboard::UpdateData(int currentSpreadPointsPanel, double lotSizePanel, double dayProfitPanel, double recoveryProfitPanel,
                            double currentProfitProfit, double currentBuyProfitMaxPanel, double currentSellProfitMaxPanel)
{
   // Update spread
   ObjectSetString(m_chart_id, m_spread_id, OBJPROP_TEXT, "Spread: " + IntegerToString(currentSpreadPointsPanel));

   // Update lot size
   ObjectSetString(m_chart_id, m_lot_id, OBJPROP_TEXT, "Lot Size: " + DoubleToString(lotSizePanel, 2));

   // Update day profit with color coding
   color profit_color = dayProfitPanel >= 0 ? clrLime : clrRed;
   ObjectSetString(m_chart_id, m_day_profit_id, OBJPROP_TEXT, "Day Profit: " + DoubleToString(dayProfitPanel, 2));
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_COLOR, profit_color);

   // Update recovery profit
   double recoveryValue = recoveryProfitPanel != DBL_MIN ? recoveryProfitPanel + currentProfitProfit : 0;
   ObjectSetString(m_chart_id, m_recovery_profit_id, OBJPROP_TEXT, "Recovery Profit: " + DoubleToString(recoveryValue, 2));

   // Update buy profit max
   ObjectSetString(m_chart_id, m_buy_profit_max_id, OBJPROP_TEXT, "Buy Profit Max: " + DoubleToString(currentBuyProfitMaxPanel, 2));

   // Update sell profit max
   ObjectSetString(m_chart_id, m_sell_profit_max_id, OBJPROP_TEXT, "Sell Profit Max: " + DoubleToString(currentSellProfitMaxPanel, 2));
}

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input bool InpFixLots = true;
input int InpBars = 20;
input int InpIndexFilter = 0;
input int InpSizeFilter = 0;
input int InpBarsN = 3;
input double InpTakeProfit = 30.0;
input double InpDayProfit = 5000.0;
input double InpStartHedgingValue = -30.0;
//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
datetime lastKnownDay = 0;
double high = 0;
double low = 0;
int heighIdx = 0;
int lowIdx = 0;
double highestHigh = 0;
double lowestLow = DBL_MAX;
CTrade trade;
CGraphicalPanel panel;
ulong cntBuy, cntSell;
MqlTick currentTick, previousTick;
double currentProfit = 0;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double currentBuyProfitMax = DBL_MIN;
double currentSellProfitMax = DBL_MIN;
double dayProfit = 0;
long currentSpreadPoints = 0;
double recoveryPoint = 0;
double recoveryProfit = DBL_MIN;
int ma8, ma20;
double InpCommition = 3.25;

double top = DBL_MIN;
double bottom = DBL_MAX;
double newTop = DBL_MIN;
double newBottom = DBL_MAX;
int direction = 0;

ulong buyPos, sellPos;
double buyStartPosition, buySLPosition;
double sellStartPosition, sellSLPosition;
int account, equity;
double fastMA8[], fastMA20[];
double lots = 0.1;
int stopTicket = 35;
CDashboard *dashboard = NULL;
//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   dashboard = new CDashboard(0, 0, 20, 20, 220, 200, clrDarkSlateGray, clrWhite);
   // set magic number
   trade.SetExpertMagicNumber(InpMagicnumber);
   ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   ma20 = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);
   cntBuy = 0;
   cntSell = 0;
   account = 0;
   equity = 0;
   dayProfit = 0;
   recoveryProfit = DBL_MIN;
   // panel.OnInit();
   return (INIT_SUCCEEDED);
}
//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
{
   if (dashboard != NULL)
   {
      dashboard.Delete();
      delete dashboard;
      dashboard = NULL;
   }
   //---
   panel.Destroy();
}
//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+
void OnTick()
{

   currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);

   CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);
   CopyBuffer(ma20, MAIN_LINE, 1, 5, fastMA20);

   CalculateLotSize();

   InpCommition = 3.25 * lots; // Update commission based on lot size

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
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
   if (newBottom < currentTick.bid && MathAbs(PipsBetwing(newBottom, currentTick.bid)) >= 3 && direction == -1)
   {
      direction = 1;
      top = newTop;
      newTop = DBL_MIN;
   }

   if (newTop > currentTick.ask && MathAbs(PipsBetwing(newTop, currentTick.ask)) >= 3 && direction == 1)
   {
      direction = -1;
      bottom = newBottom;
      newBottom = DBL_MAX;
   }

   GetProfitPositions();

   Trade();

   // Update dashboard
   if (dashboard != NULL)
   {
      dashboard.UpdateData((int)currentSpreadPoints, lots, dayProfit, recoveryProfit,
                           currentProfit, currentBuyProfitMax, currentSellProfitMax);
   }
}
//+----------------------------------------------------------------------------------------------------+
ulong executeBuy()
{
   trade.Buy(lots, _Symbol, currentTick.ask, 0, 0);
   ulong newTrade = trade.ResultOrder();
   if (newTrade == stopTicket)
   {
      int stop = 1;
   }
   return newTrade;
}

ulong executeSell()
{

   trade.Sell(lots, _Symbol, currentTick.bid, 0, 0);
   ulong newTrade = trade.ResultOrder();
   if (newTrade == stopTicket)
   {
      int stop = 1;
   }
   return newTrade;
}

void Trade()
{
   if (cntBuy == 0 && cntSell == 0)
   {
      if (fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0] && PipsBetwing(fastMA8[0], fastMA20[0]) > PipsBetwing(fastMA8[1], fastMA20[1]))
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0]  && PipsBetwing(fastMA8[0],fastMA20[0]) > PipsBetwing(fastMA8[1],fastMA20[1]))");
         Print("------------------------------------------------------------------------------------------------");
         cntBuy = executeBuy();
         currentSellProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
      else if (fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetwing(fastMA8[0], fastMA20[0]) > PipsBetwing(fastMA8[1], fastMA20[1]))
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetwing(fastMA8[0],fastMA20[0]) > PipsBetwing(fastMA8[1],fastMA20[1]))");
         Print("------------------------------------------------------------------------------------------------");
         cntSell = executeSell();
         currentBuyProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
   }
   if (cntSell > 0 && cntBuy == 0 && recoveryProfit == DBL_MIN)
   {
      if (currentSellProfit <= -20 * lots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentSellProfit <= -20 * lots)");
         Print("------------------------------------------------------------------------------------------------");
         currentBuyProfitMax = DBL_MIN;
         cntBuy = executeBuy();
         recoveryProfit -= InpCommition * 2;
         dayProfit -= InpCommition;
      }
      if (currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots && currentSellProfit >= 30 * lots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots && currentSellProfit >= 30 * lots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentSellProfit;
         currentSellProfitMax = DBL_MIN;
         processClose(cntSell);
      }
   }
   if (cntBuy > 0 && cntSell == 0 && recoveryProfit == DBL_MIN)
   {
      if (currentBuyProfit <= -20 * lots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentBuyProfit <= -20 * lots)");
         Print("------------------------------------------------------------------------------------------------");
         currentSellProfitMax = DBL_MIN;
         cntSell = executeSell();
         recoveryProfit -= InpCommition * 2;
         dayProfit -= InpCommition;
      }
      if (currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots && currentBuyProfit >= 30 * lots)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if(currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots && currentBuyProfit >= 30 * lots)");
         Print("------------------------------------------------------------------------------------------------");
         dayProfit += currentBuyProfit;
         currentBuyProfitMax = DBL_MIN;
         processClose(cntBuy);
      }
   }
   if (recoveryProfit != DBL_MIN)
   {
      if (cntBuy > 0 && cntSell > 0)
      {
         if (currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit;
            currentBuyProfitMax = DBL_MIN;
            currentSellProfitMax = currentSellProfit;
            recoveryProfit += currentBuyProfit;
            processClose(cntBuy);
         }
         if (currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit;
            currentSellProfitMax = DBL_MIN;
            currentBuyProfitMax = currentBuyProfit;
            recoveryProfit += currentSellProfit;
            processClose(cntSell);
         }
      }
      if (cntSell > 0 && cntBuy == 0 && currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= 20 * lots)
      {
         if (recoveryProfit + currentProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(cntSell > 0 && cntBuy == 0 && currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit;
            currentSellProfitMax = DBL_MIN;
            recoveryProfit = DBL_MIN;
            processClose(cntSell);
         }
         if (currentSellProfit <= 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit < 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += InpCommition * 2;
            dayProfit -= InpCommition;
            currentBuyProfitMax = DBL_MIN;
            cntBuy = executeBuy();
         }
         if (currentSellProfit > 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentSellProfit > 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += currentSellProfit;
            dayProfit += currentSellProfit;
            processClose(cntSell);
            currentSellProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            cntBuy = executeBuy();
            recoveryProfit -= InpCommition * 2;
            currentBuyProfitMax = DBL_MIN;
         }
      }
      if (cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= 20 * lots)
      {
         if (recoveryProfit + currentProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit;
            currentBuyProfitMax = DBL_MIN;
            recoveryProfit = DBL_MIN;
            processClose(cntBuy);
         }
         if (currentBuyProfit <= 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit < 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += InpCommition * 2;
            dayProfit -= InpCommition;
            currentSellProfitMax = DBL_MIN;
            cntSell = executeSell();
         }
         if (currentBuyProfit > 0)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(currentBuyProfit > 0)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += currentBuyProfit;
            dayProfit += currentBuyProfit;
            processClose(cntBuy);
            currentBuyProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            cntSell = executeSell();
            recoveryProfit -= InpCommition * 2;
            currentSellProfitMax = DBL_MIN;
         }
      }
   }
}

//+----------------------------------------------------------------------------------------------------+
bool IsNewBar()
{
   static datetime previousTime = 0;
   datetime currentTime = iTime(_Symbol, PERIOD_CURRENT, 0);
   if (previousTime != currentTime)
   {
      previousTime = currentTime;
      return true;
   }
   return false;
}

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   panel.PanelChartEvent(id, lparam, dparam, sparam);
}

bool IsNewDay()
{
   datetime currentTime = TimeCurrent();              // Get the current server time
   datetime currentDay = currentTime / 86400 * 86400; // Normalize to the start of the day (00:00)

   if (lastKnownDay != currentDay)
   {
      lastKnownDay = currentDay;
      return true;
   }
   return false;
}

double PipsBetwing(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference * 0.1);
}

void CalculateLotSize()
{
   if (InpFixLots)
   {
      lots = InpLots;
      return;
   }
   if (cntBuy == 0 && cntSell == 0)
   {
      double lotSize = InpLots;
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double oneThird = MathFloor((((accountBalance / 1000.0) / 3.0) * 2) * 10.0) / 10.0;
      // You can use accountBalance or accountEquity as needed, for example:
      lots = oneThird > 1 ? 1 : oneThird; // Example: limit lot size based on equity
   }
}

bool NormalizePrice(double &price)
{

   double tickSize = 0;
   if (!SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE, tickSize))
   {
      Print("Failed to get tick size!");
      return false;
   }
   price = NormalizeDouble(MathRound(price / tickSize) * tickSize, _Digits);

   return true;
}

void processClose(ulong &position)
{

   if (position <= 0)
      return;
   if (OrderSelect(position))
      return;

   CPositionInfo pos;
   if (!pos.SelectByTicket(position))
   {
      PositionGetDouble(POSITION_PROFIT);
      position = 0;
      return;
   }
   else
   {
      trade.PositionClose(pos.Ticket());
      position = 0;
   }
}

bool GetProfitPositions()
{

   currentProfit = 0;
   currentBuyProfit = 0;
   currentSellProfit = 0;
   CPositionInfo pos;
   if (cntBuy > 0 && pos.SelectByTicket(cntBuy))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentBuyProfit += profit;
   }
   if (cntSell > 0 && pos.SelectByTicket(cntSell))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentSellProfit += profit;
   }

   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   return true;
}
