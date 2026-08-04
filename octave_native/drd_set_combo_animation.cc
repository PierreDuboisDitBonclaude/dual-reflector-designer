#include <octave/oct.h>
#include <QApplication>

DEFUN_DLD(drd_set_combo_animation, args, ,
          "Enable or disable Qt combo-box animation for the current process.")
{
    if (args.length() != 1)
        print_usage();

    const bool enabled = args(0).bool_value();
    QApplication::setEffectEnabled(Qt::UI_AnimateCombo, enabled);
    return ovl(QApplication::isEffectEnabled(Qt::UI_AnimateCombo));
}
