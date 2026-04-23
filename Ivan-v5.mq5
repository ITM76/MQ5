
#include <Trade/Trade.mqh>

CTrade trade;
input double Lots=0.01;
input int SlPoints = 50;
input int TpPoints = 60;
double startSell,startBuy;
ulong buyPos,sellPos;

int OnInit(){
   startSell = 0;
   startBuy = 0;
   buyPos = 0;
   sellPos = 0;
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason){

   
}

void OnTick(){
   
   if(startBuy==0 && startSell==0){
      Print("Init start");
      executeBuy();
      executeSell();
   }
   double currentBuy = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   double currentSell = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   if(startBuy != 0 ){
      if(startBuy+(TpPoints*_Point) <= currentBuy){
         processClose(buyPos);
         executeBuy();
      }
      if(startBuy-(SlPoints *_Point) >= currentBuy){
         processClose(buyPos);
         startBuy = 0;
         startBuy = 0;
      }
      if(startSell == 0 && startBuy-(20 *_Point) >= currentBuy){
         executeSell();
      }
   }
   if(startSell != 0){
      if(startSell-(TpPoints*_Point) >= currentSell){
         processClose(sellPos);
         executeSell();
      }
      
      if(startSell + (SlPoints*_Point) <=currentSell){
         processClose(sellPos);
         sellPos = 0;
         startSell = 0;
      }
      if(startBuy == 0 && startSell + (20*_Point) <=currentSell){
         executeBuy();
      }
   }
}

void processClose(ulong &position){

   if(position <= 0) return;
   if(OrderSelect(position)) return;
   
   CPositionInfo pos;
   if(!pos.SelectByTicket(position)){
      position = 0;   
   }else{
      trade.PositionClose(pos.Ticket());
      position = 0;
   }
   return;
}

void executeBuy(){
  
   double entry = SymbolInfoDouble(_Symbol,SYMBOL_ASK);
   entry = NormalizeDouble(entry,_Digits);
   
   
   double sl = entry - (SlPoints * _Point);
   sl = NormalizeDouble(sl,_Digits);
   
   if(trade.Buy(Lots,_Symbol,entry,0,0)){
      startBuy = entry;
      buyPos = trade.ResultOrder();
   }
}

void executeSell(){
   
   double entry = SymbolInfoDouble(_Symbol,SYMBOL_BID);
   entry = NormalizeDouble(entry,_Digits);
   
   double sl = entry + (SlPoints * _Point);
   sl = NormalizeDouble(sl,_Digits);
   
   if(trade.Sell(Lots,_Symbol,entry,0,0)){
      startSell = entry;
      sellPos = trade.ResultOrder();
   }
}