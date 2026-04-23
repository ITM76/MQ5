
#include <Trade\Trade.mqh>

input long InpMagicNumber = 123456;
input double InpLots = 0.1;
input int InpRangeStart = 0;
input int InpRangeDuration = 600;
input int InpRangeClose = 1200;

struct RANGE_STRUCT
{
   datetime start_time;
   datetime end_time;
   datetime close_time;
   double high;
   double low;
   bool f_entry;
   bool f_high_breakout;
   bool f_low_breakout;

   RANGE_STRUCT()
   {
      start_time = 0;
      end_time = 0;
      close_time = 0;
      high = -DBL_MAX;
      low = DBL_MAX;
      f_entry = false;
      f_high_breakout = false;
      f_low_breakout = false;
   }
};

RANGE_STRUCT range;
MqlTick prevTick, lastTick;
CTrade trade;

//+------------------------------------------------------------------+
//| Expert initialization function                                   |
//+------------------------------------------------------------------+

int OnInit()
{
   trade.SetExpertMagicNumber(InpMagicNumber);
   if (_UninitReason == REASON_PARAMETERS)
   {
      CalculateRange();
   }
   return (INIT_SUCCEEDED);
}

//+------------------------------------------------------------------+
//| Expert deinitialization function                                 |
//+------------------------------------------------------------------+

void OnDeinit(const int reason)
{
   //---
}

//+------------------------------------------------------------------+
//| Expert tick function                                             |
//+------------------------------------------------------------------+

void OnTick()
{
   prevTick = lastTick;
   SymbolInfoTick(_Symbol, lastTick);

   if (lastTick.time >= range.start_time && lastTick.time < range.end_time)
   {
      range.f_entry = true;
      if (lastTick.ask > range.high)
      {
         range.high = lastTick.ask;
         DrawObjects();
      }
      if (lastTick.bid < range.low)
      {
         range.low = lastTick.bid;
         DrawObjects();
      }
   }

   if (lastTick.time >= range.close_time)
   {
      ClosePositions();
   }

   if ((InpRangeClose >= 0 && lastTick.time >= range.close_time) || (range.f_high_breakout && range.f_low_breakout) || (range.end_time == 0) || ((range.end_time != 0 && lastTick.time >= range.end_time && !range.f_entry) && CountOpenPositions() == 0))
   {
      CalculateRange();
   }
}

void CalculateRange()
{
   range.start_time = 0;
   range.end_time = 0;
   range.close_time = 0;
   range.high = -DBL_MAX;
   range.low = DBL_MAX;
   range.f_entry = false;
   range.f_high_breakout = false;
   range.f_low_breakout = false;

   int time_cycle = 86400;
   range.start_time = (lastTick.time - lastTick.time % time_cycle) + InpRangeStart * 60;
   for (int i = 0; i < 8; i++)
   {
      MqlDateTime tmp;
      TimeToStruct(range.start_time, tmp);
      int dow = tmp.day_of_week;
      if (lastTick.time >= range.start_time || dow == 6 || dow == 0)
      {
         range.start_time += time_cycle;
      }
   }

   range.end_time = range.start_time + InpRangeDuration * 60;
   for (int i = 0; i < 2; i++)
   {
      MqlDateTime tmp;
      TimeToStruct(range.end_time, tmp);
      int dow = tmp.day_of_week;
      if (dow == 6 || dow == 0)
      {
         range.end_time += time_cycle;
      }
   }

   range.close_time = (range.end_time - range.end_time % time_cycle) + InpRangeClose * 60;
   for (int i = 0; i < 3; i++)
   {
      MqlDateTime tmp;
      TimeToStruct(range.close_time, tmp);
      int dow = tmp.day_of_week;
      if (range.close_time <= range.end_time || dow == 6 || dow == 0)
      {
         range.close_time += time_cycle;
      }
   }

   DrawObjects();
}

int CountOpenPositions()
{
   int count = 0;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (PositionGetInteger(POSITION_MAGIC) == InpMagicNumber && PositionGetString(POSITION_SYMBOL) == _Symbol)
      {
         count++;
      }
   }
   return count;
}

bool ClosePositions()
{
   bool result = true;
   for (int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong ticket = PositionGetTicket(i);
      if (PositionGetInteger(POSITION_MAGIC) == InpMagicNumber && PositionGetString(POSITION_SYMBOL) == _Symbol)
      {
         if (!trade.PositionClose(ticket))
         {
            Print("Failed to close position: TradeID=", ticket, " - ", trade.ResultRetcodeDescription());
            result = false;
         }
      }
   }
   return result;
}

void CheckBreakouts()
{
   if (lastTick.time >= range.end_time && range.end_time > 0 && range.f_entry)
   {
      if (!range.f_high_breakout && lastTick.ask >= range.high)
      {
         range.f_high_breakout = true;
         // Place buy order
         trade.PositionOpen(_Symbol, ORDER_TYPE_BUY, InpLots, lastTick.ask, 0, 0, "High Breakout");
      }
      if (!range.f_low_breakout && lastTick.bid <= range.low)
      {
         range.f_low_breakout = true;
         // Place sell order
         trade.PositionOpen(_Symbol, ORDER_TYPE_SELL, InpLots, lastTick.bid, 0, 0, "Low Breakout");
      }
   }
}

void DrawObjects()
{
   ObjectDelete(NULL, "range start");
   if (range.start_time > 0)
   {
      ObjectCreate(NULL, "range start", OBJ_VLINE, 0, range.start_time, 0);
      ObjectSetInteger(NULL, "range start", OBJPROP_COLOR, clrBlue);
      ObjectSetInteger(NULL, "range start", OBJPROP_WIDTH, 2);
      ObjectSetInteger(NULL, "range start", OBJPROP_BACK, true);
   }
   ObjectDelete(NULL, "range end");
   if (range.end_time > 0)
   {
      ObjectCreate(NULL, "range end", OBJ_VLINE, 0, range.end_time, 0);
      ObjectSetInteger(NULL, "range end", OBJPROP_COLOR, clrBlue);
      ObjectSetInteger(NULL, "range end", OBJPROP_WIDTH, 2);
      ObjectSetInteger(NULL, "range end", OBJPROP_BACK, true);
   }
   ObjectDelete(NULL, "range close");
   if (range.close_time > 0)
   {
      ObjectCreate(NULL, "range close", OBJ_VLINE, 0, range.close_time, 0);
      ObjectSetInteger(NULL, "range close", OBJPROP_COLOR, clrRed);
      ObjectSetInteger(NULL, "range close", OBJPROP_WIDTH, 2);
      ObjectSetInteger(NULL, "range close", OBJPROP_BACK, true);
   }

   ObjectsDeleteAll(NULL, "range high");
   if (range.high > 0)
   {
      ObjectCreate(NULL, "range high", OBJ_TREND, 0, range.start_time, range.high, range.end_time, range.high);
      ObjectSetInteger(NULL, "range high", OBJPROP_COLOR, clrBlue);
      ObjectSetInteger(NULL, "range high", OBJPROP_WIDTH, 2);
      ObjectSetInteger(NULL, "range high", OBJPROP_BACK, true);

      ObjectCreate(NULL, "range high ", OBJ_TREND, 0, range.end_time, range.high, range.close_time, range.high);
      ObjectSetInteger(NULL, "range high ", OBJPROP_COLOR, clrRed);
      ObjectSetInteger(NULL, "range high ", OBJPROP_BACK, true);
      ObjectSetInteger(NULL, "range high ", OBJPROP_STYLE, STYLE_DOT);
   }

   ObjectsDeleteAll(NULL, "range low");
   if (range.low > 0 && range.low < DBL_MAX)
   {
      ObjectCreate(NULL, "range low", OBJ_TREND, 0, range.start_time, range.low, range.end_time, range.low);
      ObjectSetInteger(NULL, "range low", OBJPROP_COLOR, clrBlue);
      ObjectSetInteger(NULL, "range low", OBJPROP_WIDTH, 2);
      ObjectSetInteger(NULL, "range low", OBJPROP_BACK, true);

      ObjectCreate(NULL, "range low ", OBJ_TREND, 0, range.end_time, range.low, range.close_time, range.low);
      ObjectSetInteger(NULL, "range low ", OBJPROP_COLOR, clrRed);
      ObjectSetInteger(NULL, "range low ", OBJPROP_BACK, true);
      ObjectSetInteger(NULL, "range low ", OBJPROP_STYLE, STYLE_DOT);
   }
}
