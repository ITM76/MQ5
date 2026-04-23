//+------------------------------------------------------------------+
//|                                                     Ivan-v32.mq5 |
//|                                         Copyright 2025, YourName |
//|                                                 https://mql5.com |
//| 01.06.2025 - Initial release                                     |
//+------------------------------------------------------------------+
#property copyright "Copyright 2025, YourName"
#property link "https://mql5.com"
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
   string m_buy_profit_id;
   string m_sell_profit_id;
   string m_losing_profit_id;

 public:
   CDashboard(long chart_id, int subwin, int x, int y, int width, int height,
              color bg_color, color text_color, string font, int font_size);
   ~CDashboard();

   void UpdateData(int currentSpreadPoints, double lot, double dayProfit, double recoveryProfit,
                   double currentProfit, double currentBuyProfitMax, double currentSellProfitMax,
                   double buyProfit, double sellProfit, double losingProfit);
   void Delete();
};

input group "General Settings";
static input long InpMagicnumber = 123456;
static input double InpLots = 1.0;
static input bool InpFixLots = true;
//+------------------------------------------------------------------+
input group "Trading Settings";
static input double InpCommission = 3.25; // Commission per lot
static input int MinCloseProfit = 20;
static input int MinPullBack = 20;
static input int MaxTradeLoss = -20;

double tradingLots = 0.1;
ulong cntBuy, cntSell;
MqlTick currentTick, previousTick;
CTrade trade;
CGraphicalPanel panel;
long currentSpreadPoints = 0;
double commission = 3.25;
double dayProfit = 0;
double recoveryProfit = DBL_MIN;
double currentBuyProfitMax = -10000;
double currentSellProfitMax = -10000;
double currentBuyProfit = 0;
double currentSellProfit = 0;
double buyProfit = 0;
double sellProfit = 0;
double losingProfit = 0;
double buyPositionPrice = 0;
double sellPositionPrice = 0;
double currentProfit = 0;
double recoveryProfitPoint = 0;

CDashboard *dashboard = NULL;

int ma8, ma20;
double fastMA8[], fastMA20[];

int stopTicket = 21;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicnumber);
   dashboard = new CDashboard(0, 0, 20, 20, 220, 220, clrDarkSlateGray, clrWhite);
   cntBuy = 0;
   cntSell = 0;

   ma8 = iMA(_Symbol, PERIOD_CURRENT, 8, 0, MODE_SMA, PRICE_CLOSE);
   ma20 = iMA(_Symbol, PERIOD_CURRENT, 20, 0, MODE_SMA, PRICE_CLOSE);

   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
   currentSpreadPoints = SymbolInfoInteger(Symbol(), SYMBOL_SPREAD);
   CopyBuffer(ma8, MAIN_LINE, 1, 5, fastMA8);
   CopyBuffer(ma20, MAIN_LINE, 1, 5, fastMA20);

   // Calculate lot size
   CalculateLotSize();

   // get tick
   previousTick = currentTick;
   if (!SymbolInfoTick(_Symbol, currentTick))
   {
      Print("Failed to get current tick!");
      return;
   }

   GetProfitPositions();
   Trade();

   // Update dashboard
   if (dashboard != NULL)
   {
      dashboard.UpdateData((int)currentSpreadPoints, tradingLots, dayProfit, recoveryProfit,
                           currentProfit, currentBuyProfitMax, currentSellProfitMax, buyProfit, sellProfit, losingProfit);
   }
}

ulong executeBuy()
{
   trade.Buy(tradingLots, _Symbol, currentTick.ask, 0, 0);
   ulong newTrade = trade.ResultOrder();
   buyPositionPrice = currentTick.ask; // Store the buy position price
   if (newTrade == stopTicket)
   {
      int stop = 1;
   }
   return newTrade;
}

ulong executeSell()
{

   trade.Sell(tradingLots, _Symbol, currentTick.bid, 0, 0);
   ulong newTrade = trade.ResultOrder();
   sellPositionPrice = currentTick.bid; // Store the sell position price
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
      if (currentSpreadPoints < 5)
      {
         if (fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(fastMA20[0] < fastMA8[0] && fastMA20[1] < fastMA8[1] && currentTick.ask > fastMA8[0]  && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
            Print("------------------------------------------------------------------------------------------------");
            cntBuy = executeBuy();
            GetProfitPositions();
            buyProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            buyProfit += currentBuyProfit;
            currentBuyProfitMax = -10000;          // Reset max buy profit
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
         }
         else if (fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0], fastMA20[0]) > PipsBetween(fastMA8[1], fastMA20[1]))
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if(fastMA20[0] > fastMA8[0] && fastMA20[1] > fastMA8[1] && currentTick.bid < fastMA8[0] && PipsBetween(fastMA8[0],fastMA20[0]) > PipsBetween(fastMA8[1],fastMA20[1]))");
            Print("------------------------------------------------------------------------------------------------");
            cntSell = executeSell();
            GetProfitPositions();
            sellProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            sellProfit += currentSellProfit;
            currentSellProfitMax = -10000;         // Reset max sell profit
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
         }
      }
   }
   if (recoveryProfit == DBL_MIN)
   {
      if (cntBuy > 0 && cntSell == 0)
      {
         if (currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - (commission * tradingLots);
            processClose(cntBuy);
            buyProfit = 0; // Reset buy profit after closing
            cntSell = executeSell();
            sellProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            currentSellProfitMax = -10000;              // Reset max sell profit
            dayProfit -= commission * tradingLots;      // Deduct commission from day profit
         }
         if (currentBuyProfit <= MaxTradeLoss * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfit <= MaxTradeLoss * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            currentSellProfitMax = -10000; // Reset max sell profit
            cntSell = executeSell();
            GetProfitPositions();
            sellProfit -= commission * tradingLots * 2;
            sellProfit += currentSellProfit;
            losingProfit = currentBuyProfit;
            dayProfit -= commission * tradingLots;            // Deduct commission from day profit
            recoveryProfit = currentBuyProfit;                // Set recovery profit to current buy profit
            recoveryProfit -= (commission * tradingLots) * 2; // Deduct commission from recovery profit
         }
      }
      if (cntSell > 0 && cntBuy == 0)
      {
         if (currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - (commission * tradingLots); // Add profit and deduct commission from day profit
            processClose(cntSell);
            sellProfit = 0; // Reset sell profit after closing
            cntBuy = executeBuy();
            GetProfitPositions();
            currentBuyProfitMax = -10000;              // Reset max buy profit
            buyProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            buyProfit += currentBuyProfit;
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
         }
         if (currentSellProfit <= MaxTradeLoss * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfit <= MaxTradeLoss * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            currentBuyProfitMax = -10000; // Reset max buy profit
            cntBuy = executeBuy();
            GetProfitPositions();
            losingProfit = currentSellProfit;
            buyProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            buyProfit += currentBuyProfit;
            dayProfit -= commission * tradingLots;            // Deduct commission from day profit
            recoveryProfit = currentSellProfit;               // Set recovery profit to current sell profit
            recoveryProfit -= (commission * tradingLots) * 2; // Deduct commission from recovery profit
         }
      }
   }
   else
   {
      if (cntBuy > 0 && cntSell > 0)
      {
         if (currentBuyProfit < 0 && currentSellProfit < 0)
         {
            if (PipsBetween(buyPositionPrice, sellPositionPrice) >= 12)
            {
               if (sellProfit > 0)
               {
                  if (currentSellProfitMax > currentSellProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && PipsBetween(buyPositionPrice, currentTick.ask) >= 5)
                  {
                     dayProfit += currentSellProfit;
                     processClose(cntSell);
                     GetProfitPositions();
                     recoveryProfitPoint = currentBuyProfit;
                     currentBuyProfitMax = -10000;
                     currentSellProfitMax = -10000;
                     sellProfit = 0;
                     return;
                  }
               }
               if (buyProfit > 0)
               {
                  if (currentBuyProfitMax > currentBuyProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && PipsBetween(sellPositionPrice, currentTick.bid) >= 5)
                  {
                     dayProfit += currentBuyProfit;
                     processClose(cntBuy);
                     GetProfitPositions();
                     recoveryProfitPoint = currentSellProfit;
                     currentSellProfitMax = -10000;
                     currentBuyProfitMax = -10000;
                     buyProfit = 0;
                  }
               }
            }
         }
         if (currentBuyProfit > 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell > 0 && currentBuyProfit > 0 && currentBuyProfitMax > 0 && currentBuyProfitMax > currentBuyProfit && currentBuyProfitMax - currentBuyProfit >= MinPullBack * tradingLots && currentBuyProfit >= MinCloseProfit * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentBuyProfit - (commission * tradingLots); // Add profit and deduct commission from day profit
            processClose(cntBuy);
            buyProfit = 0; // Reset buy profit after closing
            GetProfitPositions();
            recoveryProfitPoint = currentSellProfit; // Set recovery profit point to current sell profit plus commission
            currentSellProfitMax = -10000;           // Reset max sell profit
         }
         if (currentSellProfit > 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell > 0 && currentSellProfit > 0 && currentSellProfitMax > 0 && currentSellProfitMax > currentSellProfit && currentSellProfitMax - currentSellProfit >= MinPullBack * tradingLots && currentSellProfit >= MinCloseProfit * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            dayProfit += currentSellProfit - (commission * tradingLots); // Add profit and deduct commission from day profit
            processClose(cntSell);
            sellProfit = 0; // Reset sell profit after closing
            GetProfitPositions();
            recoveryProfitPoint = currentBuyProfit;
            currentBuyProfitMax = -10000; // Reset max buy profit
         }
      }
      if (cntBuy > 0 && cntSell == 0)
      {
         if (recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MinPullBack * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell == 0 && recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentProfit) >= MinPullBack * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit -= MathAbs(recoveryProfitPoint - currentBuyProfit);
            // buyProfit -= MathAbs(recoveryProfitPoint - currentBuyProfit);
            cntSell = executeSell();
            GetProfitPositions();
            sellProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            sellProfit += currentSellProfit;
            currentSellProfitMax = -10000;         // Reset max sell profit
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
         }

         if (currentBuyProfitMax > currentProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MathAbs(buyProfit) && recoveryProfitPoint < currentBuyProfit)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntBuy > 0 && cntSell == 0 && currentBuyProfitMax > currentProfit && MathAbs(currentBuyProfitMax - currentBuyProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentBuyProfit) >= MathAbs(buyProfit) && recoveryProfitPoint < currentBuyProfit)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += MathAbs(recoveryProfitPoint - currentBuyProfit);
            buyProfit += MathAbs(recoveryProfitPoint - currentBuyProfit);
            cntSell = executeSell();
            GetProfitPositions();
            sellProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            sellProfit += currentSellProfit;
            currentSellProfitMax = -10000;         // Reset max sell profit
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
            if (recoveryProfit >= MinCloseProfit * tradingLots)
            {
               processClose(cntBuy);
               buyProfit = 0;
               dayProfit += currentBuyProfit - (commission * tradingLots); // Add profit and deduct commission from day profit
               recoveryProfit = DBL_MIN;                                   // Reset recovery profit after closing
            }
         }
      }
      if (cntSell > 0 && cntBuy == 0)
      {
         if (recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentSellProfit) >= MinPullBack * tradingLots)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntSell > 0 && cntBuy == 0 && recoveryProfitPoint > currentProfit && MathAbs(recoveryProfitPoint - currentProfit) >= MinPullBack * tradingLots)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit -= MathAbs(recoveryProfitPoint - currentSellProfit);
            // sellProfit -= MathAbs(recoveryProfitPoint - currentSellProfit);
            cntBuy = executeBuy();
            GetProfitPositions();
            buyProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            buyProfit += currentBuyProfit;
            currentBuyProfitMax = -10000;          // Reset max buy profit
            dayProfit -= commission * tradingLots; // Deduct commission from day profit
         }
         if (currentSellProfitMax > currentProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentSellProfit) >= MathAbs(sellProfit) && recoveryProfitPoint < currentSellProfit)
         {
            Print("------------------------------------------------------------------------------------------------");
            Print("if (cntSell > 0 && cntBuy == 0 && currentSellProfitMax > currentProfit && MathAbs(currentSellProfitMax - currentSellProfit) >= MinPullBack * tradingLots && MathAbs(recoveryProfitPoint - currentSellProfit) >= MathAbs(sellProfit) && recoveryProfitPoint < currentSellProfit)");
            Print("------------------------------------------------------------------------------------------------");
            recoveryProfit += MathAbs(recoveryProfitPoint - currentSellProfit);
            sellProfit += MathAbs(recoveryProfitPoint - currentSellProfit);
            cntBuy = executeBuy();
            buyProfit += currentBuyProfit;
            buyProfit -= commission * tradingLots * 2; // Deduct commission from day profit
            currentBuyProfitMax = -10000;              // Reset max buy profit
            dayProfit -= commission * tradingLots;     // Deduct commission from day profit
            if (recoveryProfit >= MinCloseProfit * tradingLots)
            {
               processClose(cntSell);
               sellProfit = 0;
               dayProfit += currentSellProfit - (commission * tradingLots); // Add profit and deduct commission from day profit
               recoveryProfit = DBL_MIN;                                    // Reset recovery profit after closing
            }
         }
      }
   }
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

double PipsBetween(double value1, double value2)
{
   double pipSize = SymbolInfoDouble(_Symbol, SYMBOL_POINT);
   double pipsDifference = (value1 - value2) / pipSize;
   return round(pipsDifference * 0.1);
}

void CalculateLotSize()
{
   if (InpFixLots)
   {
      tradingLots = InpLots;
      return;
   }
   if (cntBuy == 0 && cntSell == 0)
   {
      double lotSize = InpLots;
      double accountBalance = AccountInfoDouble(ACCOUNT_BALANCE);
      double oneThird = MathFloor((((accountBalance / 1000.0) / 3.0) * 2) * 10.0) / 10.0;
      // You can use accountBalance or accountEquity as needed, for example:
      tradingLots = oneThird > 1 ? 1 : oneThird; // Example: limit lot size based on equity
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

//+------------------------------------------------------------------+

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
   m_buy_profit_id = prefix + "BuyProfit";
   m_sell_profit_id = prefix + "SellProfit";
   m_lot_id = prefix + "LotSize";
   m_losing_profit_id = prefix + "LosingProfit";

   // Create background
   // cSpell:disable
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

   // Buy Profit
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_buy_profit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buy_profit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_buy_profit_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_buy_profit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buy_profit_id, OBJPROP_FONTSIZE, m_font_size);

   // Sell Profit
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_sell_profit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sell_profit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sell_profit_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_sell_profit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sell_profit_id, OBJPROP_FONTSIZE, m_font_size);

   // Losing Profit
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_losing_profit_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_losing_profit_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_losing_profit_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_losing_profit_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_losing_profit_id, OBJPROP_FONTSIZE, m_font_size);
   // cSpell:enable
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
   ObjectDelete(m_chart_id, m_buy_profit_id);
   ObjectDelete(m_chart_id, m_sell_profit_id);
}

//+------------------------------------------------------------------+
//| Update data on the dashboard                                    |
//+------------------------------------------------------------------+
void CDashboard::UpdateData(int currentSpreadPointsPanel, double lotSizePanel, double dayProfitPanel, double recoveryProfitPanel,
                            double currentProfitProfit, double currentBuyProfitMaxPanel, double currentSellProfitMaxPanel, double buyProfitPanel, double sellProfitPanel, double losingProfitPanel)
{
   // Update spread
   ObjectSetString(m_chart_id, m_spread_id, OBJPROP_TEXT, "Spread: " + IntegerToString(currentSpreadPointsPanel));

   // Update lot size
   ObjectSetString(m_chart_id, m_lot_id, OBJPROP_TEXT, "Lot Size: " + DoubleToString(lotSizePanel, 2));

   // Update day profit with color coding
   color profit_color = dayProfitPanel >= 0 ? clrLime : clrRosyBrown;
   ObjectSetString(m_chart_id, m_day_profit_id, OBJPROP_TEXT, "Day Profit: " + DoubleToString(dayProfitPanel, 2));
   ObjectSetInteger(m_chart_id, m_day_profit_id, OBJPROP_COLOR, profit_color);

   // Update recovery profit
   // double recoveryValue = recoveryProfitPanel != DBL_MIN ? recoveryProfitPanel + currentProfitProfit : 0;
   ObjectSetString(m_chart_id, m_recovery_profit_id, OBJPROP_TEXT, "Recovery Profit: " + DoubleToString(recoveryProfitPanel, 2));

   // Update buy profit max
   ObjectSetString(m_chart_id, m_buy_profit_max_id, OBJPROP_TEXT, "Buy Profit Max: " + DoubleToString(currentBuyProfitMaxPanel, 2));

   // Update sell profit max
   ObjectSetString(m_chart_id, m_sell_profit_max_id, OBJPROP_TEXT, "Sell Profit Max: " + DoubleToString(currentSellProfitMaxPanel, 2));

   // Update buy profit
   color profit_color_buy = buyProfitPanel >= 0 ? clrLime : clrRosyBrown;
   ObjectSetString(m_chart_id, m_buy_profit_id, OBJPROP_TEXT, "Buy Profit: " + DoubleToString(buyProfitPanel, 2));
   ObjectSetInteger(m_chart_id, m_buy_profit_id, OBJPROP_COLOR, profit_color_buy);

   // Update sell profit
   color profit_color_sell = sellProfitPanel >= 0 ? clrLime : clrRosyBrown;
   ObjectSetString(m_chart_id, m_sell_profit_id, OBJPROP_TEXT, "Sell Profit: " + DoubleToString(sellProfitPanel, 2));
   ObjectSetInteger(m_chart_id, m_sell_profit_id, OBJPROP_COLOR, profit_color_sell);

   // Update losing profit
   color losing_profit_color = clrLime;
   ObjectSetString(m_chart_id, m_losing_profit_id, OBJPROP_TEXT, "Losing Profit: " + DoubleToString(losingProfitPanel, 2));
   ObjectSetInteger(m_chart_id, m_losing_profit_id, OBJPROP_COLOR, losing_profit_color);
}
