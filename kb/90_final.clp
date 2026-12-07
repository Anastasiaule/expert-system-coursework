;;; 90_final.clp — завершение вывода (салиентность -90)

(defrule F01-nothing "Специальных мер не требуется — достаточно наблюдения"
   (declare (salience -90))
   (not (recommend))
   (not (message (level error)))
   =>
   (assert (recommend (measure M-MONITOR) (priority 2)
      (reason "Событие почти не влияет на поток и безопасность"))))
