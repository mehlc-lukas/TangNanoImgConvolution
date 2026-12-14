package Conv_lib;
    typedef enum logic [3:0]{
        S_POWERUP,
        S_CMD0,
        S_CMD8,
        S_CMD55,
        S_ACMD41,
        S_CMD58,
        S_READ_CMD,
        S_WAIT,
        S_READ_DAT,
        S_READ_CRC,
        S_NXT_SEC,
        S_DRAIN,
        S_DONE,
        S_ERROR
    } sdstate_t;

    typedef struct packed {
        logic [2:0][2:0][7:0] m;
    } matrix_t;
    
    typedef struct packed {
        logic signed [2:0][2:0][7:0] m;
    } smatrix_t;

    typedef struct packed {
        logic [2:0][2:0][7:0] a;    
        logic [2:0][2:0][7:0] b;    
        logic [2:0][2:0][7:0] c;            
    } mpkt_t;
endpackage