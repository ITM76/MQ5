#property strict

#include <Trade\Trade.mqh>

CTrade trade;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+
int OnInit()
{
   CreateBuyButton("btnBuy", 10, 10);
   return INIT_SUCCEEDED;
}

//+------------------------------------------------------------------+
//| Create Buy Button                                                |
//+------------------------------------------------------------------+
void CreateBuyButton(const string name, int x, int y)
{
   if (!ObjectCreate(0, name, OBJ_BUTTON, 0, 0, 0))
      return;

   ObjectSetInteger(0, name, OBJPROP_CORNER, CORNER_LEFT_UPPER);
   ObjectSetInteger(0, name, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, name, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, name, OBJPROP_XSIZE, 80);
   ObjectSetInteger(0, name, OBJPROP_YSIZE, 25);
   ObjectSetInteger(0, name, OBJPROP_FONTSIZE, 12);
   ObjectSetInteger(0, name, OBJPROP_HIDDEN, false);
   ObjectSetInteger(0, name, OBJPROP_SELECTED, false);
   ObjectSetString(0, name, OBJPROP_TEXT, "Buy");
}

//+------------------------------------------------------------------+
//| Handle Button Click                                              |
//+------------------------------------------------------------------+
void OnChartEvent(const int id,
                  const long &lparam,
                  const double &dparam,
                  const string &sparam)
{
   if (id == CHARTEVENT_OBJECT_CLICK && sparam == "btnBuy")
   {
      Print("Buy button clicked. Sending market order...");

      double lotSize = 0.1;
      if (trade.Buy(lotSize, _Symbol))
      {
         Print("Buy order placed successfully.");
      }
      else
      {
         Print("Failed to place Buy order. Error: ", GetLastError());
      }
   }
}
