#include <Controls/Dialog.mqh>
#include <Controls/Defines.mqh>

#undef CONTROLS_DIALOG_COLOR_CLIENT_BG
#define CONTROLS_DIALOG_COLOR_CLIENT_BG C'20, 20, 20'

//Inputs
input group "=== Panel Inputs ==="
static input int InpPanelWidth = 260;
static input int InpPanelHeight = 230;
static input int InpPanelFontSize = 13;
static input color InpPanelTxtColor = clrWhiteSmoke;

class  CGraphicalPanel : public CAppDialog
{
    private:
        // private methods
        bool CheckInputs();
        bool CreatePanel();

    public:
        void CGraphicalPanel();
        void ~CGraphicalPanel();
        bool OnInit();

        void PanelChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam);

};

void CGraphicalPanel :: CGraphicalPanel(void){}

void CGraphicalPanel :: ~CGraphicalPanel(void){}

bool CGraphicalPanel :: OnInit(void){

    if(!CheckInputs()){return false;}
    if(!this.CreatePanel() ){return false;}

    return true;
}

bool CGraphicalPanel::CheckInputs(void){

    if(InpPanelWidth <= 0){
        Print("Panel width <= 0");
        return false;
    }

    if(InpPanelHeight <= 0){
        Print("Panel height <= 0");
        return false;
    }

    if(InpPanelFontSize <= 0){
        Print("Panel font size <= 0");
        return false;
    }

    return true;
}

bool CGraphicalPanel :: CreatePanel(void){

    this.Create(NULL,"Info",0,0,0, InpPanelWidth,InpPanelHeight);
    //this.BackColor(CONTROLS_DIALOG_COLOR_CLIENT_BG, C'30, 30, 30');
    if(!Run()){
        Print("Faild to run panel");
        return false;
    }
    //ChartRedraw();
    return true;
}

void CGraphicalPanel::PanelChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam){
    ChartEvent(id,lparam,dparam,sparam);
}
