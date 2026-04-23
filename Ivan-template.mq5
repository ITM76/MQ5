#include <Trade/Trade.mqh>

//+------------------------------------------------------------------+
//| Inputs                                                           |
//+------------------------------------------------------------------+
static input long    InpMagicnumber = 123456;
static input double  InpLots = 0.01;

//+------------------------------------------------------------------+
//| Global variables                                                 |
//+------------------------------------------------------------------+
CTrade trade;
MqlTick currentTick;

int OnInit(){
   //check user inputs
   if(!CheckInputs()){
      return INIT_PARAMETERS_INCORRECT;
   }
   
   // set magic number
   trade.SetExpertMagicNumber(InpMagicnumber);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason){

}

void OnTick(){

   //get tick
   if(!SymbolInfoTick(_Symbol,currentTick)){
      Print("Failed to get current tick!" );
      return;
   } 
   
}

//+------------------------------------------------------------------+
//| Functions                                                        |
//+------------------------------------------------------------------+

bool CheckInputs(){

   if(InpMagicnumber <= 0){
      Alert("Wrong inputs: Magic number <= 0!");
      return false;
   }
   if(InpLots <= 0){
      Alert("Wrong inputs: Lot size <= 0!");
      return false;
   }
   
   return true;
}
