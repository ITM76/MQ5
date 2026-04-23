
#include <GraphicalPanel.mqh>
typedef void (*OnButtonClickCallback)(const string buttonName);
OnButtonClickCallback g_onClickCallback;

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
   string m_buy_profit_min_id;
   string m_sell_profit_max_id;
   string m_sell_profit_min_id;
   string m_buy_profit_id;
   string m_sell_profit_id;
   string m_losing_profit_id;

   // Button IDs
   string m_buy_button_id;
   string m_sell_button_id;
   string m_close_buy_button_id;
   string m_close_sell_button_id;

 public:
   CDashboard(long chart_id, int subwin, int x, int y, int width, int height,
              color bg_color, color text_color, string font, int font_size);
   ~CDashboard();

   void UpdateData(int currentSpreadPoints, double lot, double dayProfit, double recoveryProfit,
                   double currentProfit, double currentBuyProfitMax, double currentSellProfitMax,
                   double currentBuyProfitMin, double currentSellProfitMin,
                   double buyProfit, double sellProfit, double losingProfit);
   void Delete();

   // Callback function pointers
   void *m_buyCallback();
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
   m_buy_profit_min_id = prefix + "BuyProfitMin";
   m_sell_profit_min_id = prefix + "SellProfitMin";
   m_buy_profit_id = prefix + "BuyProfit";
   m_sell_profit_id = prefix + "SellProfit";
   m_lot_id = prefix + "LotSize";
   m_losing_profit_id = prefix + "LosingProfit";

   // Button IDs
   m_buy_button_id = prefix + "BuyButton";
   m_sell_button_id = prefix + "SellButton";
   m_close_buy_button_id = prefix + "CloseBuyButton";
   m_close_sell_button_id = prefix + "CloseSellButton";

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

   // Buy Profit Min
   ObjectCreate(m_chart_id, m_buy_profit_min_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buy_profit_min_id, OBJPROP_XDISTANCE, m_x + 150);
   ObjectSetInteger(m_chart_id, m_buy_profit_min_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_buy_profit_min_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buy_profit_min_id, OBJPROP_FONTSIZE, m_font_size);

   // Sell Profit Max
   y_offset += line_height;
   ObjectCreate(m_chart_id, m_sell_profit_max_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_XDISTANCE, m_x + 10);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sell_profit_max_id, OBJPROP_FONTSIZE, m_font_size);

   // Sell Profit Min
   ObjectCreate(m_chart_id, m_sell_profit_min_id, OBJ_LABEL, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sell_profit_min_id, OBJPROP_XDISTANCE, m_x + 150);
   ObjectSetInteger(m_chart_id, m_sell_profit_min_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_sell_profit_min_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sell_profit_min_id, OBJPROP_FONTSIZE, m_font_size);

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

   // Create buttons
   int button_width = 80;
   int button_height = 30;
   int button_margin = 10;

   // Buy button
   y_offset += line_height + 10;
   ObjectCreate(m_chart_id, m_buy_button_id, OBJ_BUTTON, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_XDISTANCE, m_x + button_margin);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_XSIZE, button_width);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_YSIZE, button_height);
   ObjectSetString(m_chart_id, m_buy_button_id, OBJPROP_TEXT, "BUY");
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_BGCOLOR, clrForestGreen);
   ObjectSetInteger(m_chart_id, m_buy_button_id, OBJPROP_FONTSIZE, m_font_size);

   // Sell button
   ObjectCreate(m_chart_id, m_sell_button_id, OBJ_BUTTON, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_XDISTANCE, m_x + button_margin + button_width + button_margin);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_XSIZE, button_width);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_YSIZE, button_height);
   ObjectSetString(m_chart_id, m_sell_button_id, OBJPROP_TEXT, "SELL");
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_BGCOLOR, clrFireBrick);
   ObjectSetInteger(m_chart_id, m_sell_button_id, OBJPROP_FONTSIZE, m_font_size);

   // Close All Buy button
   y_offset += button_height + 5;
   ObjectCreate(m_chart_id, m_close_buy_button_id, OBJ_BUTTON, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_XDISTANCE, m_x + button_margin);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_XSIZE, button_width);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_YSIZE, button_height);
   ObjectSetString(m_chart_id, m_close_buy_button_id, OBJPROP_TEXT, "Close Buy");
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_BGCOLOR, clrDarkGreen);
   ObjectSetInteger(m_chart_id, m_close_buy_button_id, OBJPROP_FONTSIZE, m_font_size);

   // Close All Sell button
   ObjectCreate(m_chart_id, m_close_sell_button_id, OBJ_BUTTON, m_subwin, 0, 0);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_XDISTANCE, m_x + button_margin + button_width + button_margin);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_YDISTANCE, m_y + y_offset);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_XSIZE, button_width);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_YSIZE, button_height);
   ObjectSetString(m_chart_id, m_close_sell_button_id, OBJPROP_TEXT, "Close Sell");
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_COLOR, m_text_color);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_BGCOLOR, clrDarkRed);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_FONTSIZE, m_font_size);
   ObjectSetInteger(m_chart_id, m_close_sell_button_id, OBJPROP_SELECTABLE, false);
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
   ObjectDelete(m_chart_id, m_buy_profit_min_id);
   ObjectDelete(m_chart_id, m_sell_profit_min_id);
   ObjectDelete(m_chart_id, m_buy_profit_id);
   ObjectDelete(m_chart_id, m_sell_profit_id);
}

//+------------------------------------------------------------------+
//| Update data on the dashboard                                    |
//+------------------------------------------------------------------+
void CDashboard::UpdateData(int currentSpreadPointsPanel, double lotSizePanel, double dayProfitPanel, double recoveryProfitPanel,
                            double currentProfitProfit, double currentBuyProfitMaxPanel, double currentSellProfitMaxPanel,
                            double currentBuyProfitMinPanel, double currentSellProfitMinPanel, double buyProfitPanel,
                            double sellProfitPanel, double losingProfitPanel)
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

   ObjectSetString(m_chart_id, m_buy_profit_min_id, OBJPROP_TEXT, "Buy Profit Min: " + DoubleToString(currentBuyProfitMinPanel, 2));

   // Update sell profit max
   ObjectSetString(m_chart_id, m_sell_profit_max_id, OBJPROP_TEXT, "Sell Profit Max: " + DoubleToString(currentSellProfitMaxPanel, 2));

   ObjectSetString(m_chart_id, m_sell_profit_min_id, OBJPROP_TEXT, "Sell Profit Min: " + DoubleToString(currentSellProfitMinPanel, 2));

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

void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if (id == CHARTEVENT_OBJECT_CLICK)
   {
      if (ObjectFind(0, sparam) >= 0)
      {
         if (g_onClickCallback != NULL)
         {
            g_onClickCallback(sparam);
         }
      }
   }
}

void SetButtonClickCallback(OnButtonClickCallback callback)
{
   g_onClickCallback = callback;
}

void HandleDashboardEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
{
   if (id == CHARTEVENT_OBJECT_CLICK)
   {
      if (ObjectFind(0, sparam) >= 0)
      {
         if (g_onClickCallback != NULL)
         {
            g_onClickCallback(sparam);
         }
      }
   }
}