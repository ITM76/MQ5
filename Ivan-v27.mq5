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
input double InpCommition = 3.25;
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
CPositionInfo posInfo;
CGraphicalPanel panel;
ulong cntBuy, cntSell;
ulong cntRecoveryBuy, cntRecoverySell;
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
int stopTicket = 12;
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
   cntRecoveryBuy = 0;
   cntRecoverySell = 0;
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

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, InpBars);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);
   if (newBottom != DBL_MAX)
   {
      ObjectDelete(NULL, "newBottom");
      ObjectCreate(NULL, "newBottom", OBJ_TREND, 0, time1, newBottom, time2, newBottom);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newBottom", OBJPROP_COLOR, clrGreen);
   }
   if (bottom != DBL_MAX)
   {
      ObjectDelete(NULL, "bottom");
      ObjectCreate(NULL, "bottom", OBJ_TREND, 0, time1, bottom, time2, bottom);
      ObjectSetInteger(NULL, "bottom", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "bottom", OBJPROP_COLOR, clrRed);
   }
   if (newTop != DBL_MIN)
   {
      ObjectDelete(NULL, "newTop");
      ObjectCreate(NULL, "newTop", OBJ_TREND, 0, time1, newTop, time2, newTop);
      ObjectSetInteger(NULL, "newTop", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "newTop", OBJPROP_COLOR, clrGreen);
   }
   if (top != DBL_MIN)
   {
      ObjectDelete(NULL, "top");
      ObjectCreate(NULL, "top", OBJ_TREND, 0, time1, top, time2, top);
      ObjectSetInteger(NULL, "top", OBJPROP_WIDTH, 3);
      ObjectSetInteger(NULL, "top", OBJPROP_COLOR, clrRed);
   }
   /*if (IsNewDay())
   {
   }
   if (IsNewBar())
   {
   }*/

   GetProfitPositions();

   // currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   // currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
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
      if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.ask) > 3)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) < fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.ask) > 3)");
         Print("------------------------------------------------------------------------------------------------");
         cntSell = executeSell();
         currentSellProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
      if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.bid) > 3)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (iClose(_Symbol, PERIOD_CURRENT, 1) > fastMA8[1] && PipsBetwing(fastMA8[1], currentTick.bid) > 3)");
         Print("------------------------------------------------------------------------------------------------");
         cntBuy = executeBuy();
         currentBuyProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
   }
   if ((cntBuy > 0 && cntSell == 0) || (cntSell > 0 && cntBuy == 0))
   {
      if (cntBuy > 0 && cntSell == 0)
      {
         if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20 * lots && currentBuyProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentBuyProfitMax - currentBuyProfit >= 20 * lots && currentBuyProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - InpCommition;
            processClose(cntBuy);
            if (dayProfit < InpDayProfit)
            {
               cntSell = executeSell();
               currentSellProfitMax = DBL_MIN;
               dayProfit -= InpCommition;
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30 * lots && top > currentTick.bid && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >=30 && top > currentTick.bid && MathAbs(PipsBetwing(top,currentTick.bid)) >= 3)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - InpCommition;
            recoveryProfit = DBL_MIN;
            processClose(cntBuy);
         }

         if (cntBuy > 0 && currentBuyProfit <= -20 * lots && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && currentBuyProfit <= -20 * lots && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            cntSell = executeSell();
            cntRecoverySell = executeSell();
            currentSellProfitMax = DBL_MIN;
            dayProfit -= InpCommition * 2;
            recoveryProfit -= InpCommition * 4;
         }
      }
      if (cntSell > 0 && cntBuy == 0)
      {
         if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20 * lots && currentSellProfit >= 20 * lots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryProfit == DBL_MIN && currentSellProfitMax - currentSellProfit >= 20 * lots && currentSellProfit >= 20 * lots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - InpCommition;
            processClose(cntSell);
            if (dayProfit < InpDayProfit)
            {
               cntBuy = executeBuy();
               currentBuyProfitMax = DBL_MIN;
               dayProfit -= InpCommition;
            }
         }
         if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30 * lots && bottom < currentTick.ask && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (recoveryPoint != DBL_MIN && recoveryProfit + currentProfit >= 30 * lots && bottom < currentTick.ask && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - InpCommition;
            recoveryProfit = DBL_MIN;
            processClose(cntSell);
         }

         if (cntSell > 0 && currentSellProfit <= -20 * lots && recoveryProfit == DBL_MIN)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntSell > 0 && currentSellProfit <= -20 * lots && recoveryProfit == DBL_MIN)");
            Print("------------------------------------------------------------------------------------------------");
            cntBuy = executeBuy();
            cntRecoveryBuy = executeBuy();
            currentBuyProfitMax = DBL_MIN;
            dayProfit -= InpCommition * 2;
            recoveryProfit -= InpCommition * 4;
         }
      }
   }
   if (recoveryProfit != DBL_MIN && (cntRecoveryBuy > 0 || cntRecoverySell > 0))
   {
      CPositionInfo pos;
      if (cntRecoveryBuy > 0 && recoveryProfit + currentProfit > 0)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntRecoveryBuy > 0 && recoveryProfit + currentProfit > 0)");
         Print("------------------------------------------------------------------------------------------------");
         /*dayProfit += currentSellProfit - InpCommition;
         recoveryProfit += currentSellProfit;
         processClose(cntSell);
         if (cntRecoveryBuy > 0 && pos.SelectByTicket(cntRecoveryBuy))
         {
            double profit = PositionGetDouble(POSITION_PROFIT);
            dayProfit += profit;
            recoveryProfit += profit;
         }
         processClose(cntRecoveryBuy);
         currentBuyProfitMax = DBL_MIN;*/
         dayProfit += (currentSellProfit - InpCommition) + (currentBuyProfit - InpCommition);
         recoveryProfit = DBL_MIN;
         processClose(cntBuy);
         processClose(cntSell);
         processClose(cntRecoveryBuy);
         cntBuy = executeBuy();
         currentBuyProfitMax = DBL_MIN;
         dayProfit -= InpCommition;
      }
      if (cntRecoverySell > 0 && recoveryProfit + currentProfit > 0)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntRecoverySell > 0 && recoveryProfit + currentProfit > 0)");
         Print("------------------------------------------------------------------------------------------------");
         /*dayProfit += currentBuyProfit - InpCommition;
         recoveryProfit += currentBuyProfit;
         processClose(cntBuy);
         if (cntRecoverySell > 0 && pos.SelectByTicket(cntRecoverySell))
         {
            double profit = PositionGetDouble(POSITION_PROFIT);
            dayProfit += profit;
            recoveryProfit += profit;
         }
         processClose(cntRecoverySell);
         currentSellProfitMax = DBL_MIN;*/
            dayProfit += (currentBuyProfit - InpCommition) + (currentSellProfit - InpCommition);
            recoveryProfit = DBL_MIN;
            processClose(cntBuy);
            processClose(cntSell);
            processClose(cntRecoverySell);
            cntSell = executeSell();
            currentSellProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
      }
      if (cntRecoveryBuy > 0)
      {

         pos.SelectByTicket(cntRecoveryBuy);
         double profit = PositionGetDouble(POSITION_PROFIT);
         if (profit <= -20)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(cntRecoveryBuy > 0 && pos.SelectByTicket(cntRecoveryBuy))");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += profit;
            recoveryProfit += profit;
            processClose(cntRecoveryBuy);
            cntRecoverySell = executeSell();
            currentSellProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition * 2;
         }
      }
      if (cntRecoverySell > 0)
      {
         pos.SelectByTicket(cntRecoverySell);
         double profit = PositionGetDouble(POSITION_PROFIT);
         if (profit <= -20)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(cntRecoverySell > 0 && pos.SelectByTicket(cntRecoverySell))");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += profit;
            recoveryProfit += profit;
            processClose(cntRecoverySell);
            cntRecoveryBuy = executeBuy();
            currentBuyProfitMax = DBL_MIN;
            dayProfit -= InpCommition;
            recoveryProfit -= InpCommition * 2;
         }
      }
   }

   /*if (cntBuy > 0 && cntSell > 0)
   {
      if (cntBuy > 0 && cntSell > 0 && currentTick.ask > fastMA8[0] && currentTick.bid > top && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell > 0 && currentTick.ask > fastMA8[0] && currentTick.bid > top && MathAbs(PipsBetwing(top, currentTick.bid)) >= 3)");
         Print("------------------------------------------------------------------------------------------------");
         processClose(cntSell);
         recoveryPoint = currentBuyProfit;
         currentSellProfitMax = DBL_MIN;
         recoveryProfit += currentSellProfit - InpCommition;
         dayProfit += currentSellProfit - InpCommition;
         currentSellProfit = 0;
         currentSellProfitMax = 0;
      }
      if (cntBuy > 0 && cntSell > 0 && currentTick.bid < fastMA8[0] && currentTick.ask < bottom && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)
      {
         Print("------------------------------------------------------------------------------------------------");
         Print("if (cntBuy > 0 && cntSell > 0 && currentTick.bid < fastMA8[0] && currentTick.ask < bottom && MathAbs(PipsBetwing(bottom, currentTick.ask)) >= 3)");
         Print("------------------------------------------------------------------------------------------------");
         processClose(cntBuy);
         recoveryPoint = currentSellProfit;
         currentBuyProfit = DBL_MIN;
         recoveryProfit += currentBuyProfit - InpCommition;
         dayProfit += currentBuyProfit - InpCommition;
         currentBuyProfit = 0;
         currentBuyProfitMax = 0;
      }
   }*/
}

//+----------------------------------------------------------------------------------------------------+
void HighLow1()
{
   // calculate heigh/low
   heighIdx = iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBars, 1);
   lowIdx = iLowest(_Symbol, PERIOD_CURRENT, MODE_LOW, InpBars, 1);
   high = iHigh(_Symbol, PERIOD_CURRENT, heighIdx);
   low = iLow(_Symbol, PERIOD_CURRENT, lowIdx);

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, InpBars);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

   // heigh
   ObjectDelete(NULL, "high");
   ObjectCreate(NULL, "high", OBJ_TREND, 0, time1, high, time2, high);
   ObjectSetInteger(NULL, "high", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "high", OBJPROP_COLOR, CheckIndexFilter(heighIdx) && CheckSizeFilter() ? clrLime : clrBlack);

   // low
   ObjectDelete(NULL, "low");
   ObjectCreate(NULL, "low", OBJ_TREND, 0, time1, low, time2, low);
   ObjectSetInteger(NULL, "low", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "low", OBJPROP_COLOR, CheckIndexFilter(lowIdx) && CheckSizeFilter() ? clrLime : clrBlack);

   // index filter
   ObjectDelete(NULL, "indexFilter");
   if (InpIndexFilter > 0)
   {
      datetime timeIF1 = iTime(_Symbol, PERIOD_CURRENT, (int)(InpBars - round(InpBars * InpIndexFilter * 0.01)));
      datetime timeIF2 = iTime(_Symbol, PERIOD_CURRENT, (int)(round(InpBars * InpIndexFilter * 0.01)));
      ObjectCreate(NULL, "indexFilter", OBJ_TREND, 0, timeIF1, low, timeIF2, high);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_BACK, true);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_FILL, true);
      ObjectSetInteger(NULL, "indexFilter", OBJPROP_COLOR, clrMintCream);
   }

   // text
   ObjectDelete(NULL, "text");
   ObjectCreate(NULL, "text", OBJ_TEXT, 0, time2, low);
   ObjectSetInteger(NULL, "text", OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   ObjectSetInteger(NULL, "text", OBJPROP_COLOR, clrWhite);
   ObjectSetString(NULL, "text", OBJPROP_TEXT, "Bars:" + (string)InpBars + " index filter:" + DoubleToString(PipsBetwingHeigthLow(), 0) + " high index:" + (string)heighIdx + " low index:" + (string)lowIdx + " size:" + DoubleToString((high - low) / _Point));
}

void HighLow2()
{
   highestHigh = 0;
   lowestLow = DBL_MAX;
   for (int i = InpBarsN + 1; i < 50; i++)
   {
      double high2 = iHigh(_Symbol, PERIOD_CURRENT, i);
      if (iHighest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
      {
         highestHigh = MathMax(high2, highestHigh);
      }
      double low2 = iLow(_Symbol, PERIOD_CURRENT, i);
      if (iLowest(_Symbol, PERIOD_CURRENT, MODE_HIGH, InpBarsN * 2 + 1, i - InpBarsN) == i)
      {
         lowestLow = MathMin(low2, lowestLow);
      }
   }

   datetime time1 = iTime(_Symbol, PERIOD_CURRENT, 50);
   datetime time2 = iTime(_Symbol, PERIOD_CURRENT, 1);

   // heigh
   ObjectDelete(NULL, "high2");
   ObjectCreate(NULL, "high2", OBJ_TREND, 0, time1, highestHigh, time2, highestHigh);
   ObjectSetInteger(NULL, "high2", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "high2", OBJPROP_COLOR, clrRed);

   // low
   ObjectDelete(NULL, "low2");
   ObjectCreate(NULL, "low2", OBJ_TREND, 0, time1, lowestLow, time2, lowestLow);
   ObjectSetInteger(NULL, "low2", OBJPROP_WIDTH, 3);
   ObjectSetInteger(NULL, "low2", OBJPROP_COLOR, clrRed);
}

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

double PipsBetwingHeigthLow()
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (high - low) / pipSize;
   return round(pipsDifference * 0.1);
}

double PipsBetwing(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference * 0.1);
}

bool CheckSizeFilter()
{

   if (InpSizeFilter > 0 && (high - low) > InpSizeFilter * _Point)
   {
      return false;
   }

   return true;
}

bool CheckIndexFilter(int index)
{

   if (InpIndexFilter > 0 && (index <= round(InpBars * InpIndexFilter * 0.01) || index > round(InpBars * InpIndexFilter * 0.01)))
   {
      return false;
   }

   return true;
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
   /*for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      Print(pos.SelectByIndex(i));
      if (pos.SelectByIndex(i) && pos.Symbol() == _Symbol && pos.Magic() == InpMagicnumber)
      {
         double profit = pos.Profit();
         Print(pos.Type(),pos.Profit());
         if (pos.Type() == POSITION_TYPE_SELL)
         {
            currentBuyProfit += profit;
            currentProfit += profit;
            currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
         }
         else if (pos.Type() == POSITION_TYPE_BUY)
         {
            currentSellProfit += profit;
            currentProfit += profit;
            currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
         }
      }
   }*/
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
   if (cntRecoveryBuy > 0 && pos.SelectByTicket(cntRecoveryBuy))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentBuyProfit += profit;
   }
   if (cntRecoverySell > 0 && pos.SelectByTicket(cntRecoverySell))
   {
      double profit = PositionGetDouble(POSITION_PROFIT);
      currentProfit += profit;
      currentSellProfit += profit;
   }
   currentBuyProfitMax = MathMax(currentBuyProfitMax, currentBuyProfit);
   currentSellProfitMax = MathMax(currentSellProfitMax, currentSellProfit);
   return true;
}
